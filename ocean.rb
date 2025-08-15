#!/usr/bin/env ruby

# ======================================
# Copyright (c) 2025 Daniel Bradbury
# SPDX-License-Identifier: BSD-2-Clause
# ======================================

# Includes

require 'io/console'
require 'readline'

# Special character codes

CHAR_CTRL_A = 1.chr
CHAR_CTRL_B = 2.chr
CHAR_CTRL_C = 3.chr
CHAR_CTRL_E = 5.chr
CHAR_CTRL_F = 6.chr
CHAR_CTRL_G = 7.chr
CHAR_CTRL_N = 14.chr
CHAR_CTRL_P = 16.chr
CHAR_CTRL_S = 19.chr
CHAR_CTRL_V = 22.chr
CHAR_CTRL_X = 24.chr
CHAR_CTRL_FSLASH = 31.chr
CHAR_DELETE = 127.chr
CHAR_VISUAL_NEWLINE = "\r\n" # Special newline used for rendering text

# ANSI escape sequences

ANSI_CLEAR_ALL = "\e[2J\e[f"
ANSI_CLEAR_REMAINING = "\e[0J"
ANSI_CLEAR_TO_LINE_END = "\e[0K"
ANSI_COLOR_HIGHLIGHT = "\e[96m"
ANSI_COLOR_NORMAL = "\e[0m"
ANSI_COLOR_REVERSE = "\e[7m"
ANSI_CURSOR_BACK = "\e[1D"
ANSI_CURSOR_HIDE = "\e[?25l"
ANSI_CURSOR_SHOW = "\e[?25h"
ANSI_HOME = "\e[H"

# Global values

$content_buffer = []
if ARGV[0]
    $content_buffer = File.read(ARGV[0]).chars
    $current_file_name = ARGV[0]
end
$content_history = []
$cursor_pos_history = []
$cursor_pos = 0
$escaped_input = false
$stdout_buffer = ""

# Output handling

def buf_print(input)
    $stdout_buffer << input
end

def buf_flush
    print($stdout_buffer)
    STDOUT.flush()
    $stdout_buffer = ""
end

# File content handling

def process_char(char)
    push_to_history()

    case char
    when "\r"
        char = "\n"
    when "\t"
        4.times do
            $content_buffer.insert($cursor_pos, " ")
            move_cursor_forward()
        end
        return true
    when "\e"
        $escaped_input = true
        return true
    end

    valid_characters_regex = /[[:print:]|[\n]]/

    if char =~ valid_characters_regex
        $content_buffer.insert($cursor_pos, char)
        move_cursor_forward()
        return true
    end
    return false
end

def delete_char(position)
    push_to_history()
    $content_buffer.delete_at(position)
end

def push_to_history
    $content_history.append($content_buffer[0..-1])
    $cursor_pos_history.append($cursor_pos)
end

def content_undo
    $content_buffer = $content_history.pop
    $cursor_pos = $cursor_pos_history.pop
end

def write_content_to_file
    if (defined? $current_file_name)
        File.write($current_file_name, $content_buffer.join())
    end
end

# Cursor control

def move_cursor_back
    $cursor_pos = $cursor_pos - 1
end

def move_cursor_forward
    $cursor_pos = $cursor_pos + 1
end

def move_cursor_beginning
    new_pos = 0
    (0...$cursor_pos).reverse_each do |seek_pos|
        if ($content_buffer[seek_pos] == "\n")
            new_pos = seek_pos+1
            break
        end
    end
    $cursor_pos = new_pos
end

def move_cursor_end
    new_pos = $content_buffer.length
    ($cursor_pos..$content_buffer.length).each do |seek_pos|
        if ($content_buffer[seek_pos] == "\n")
            new_pos = seek_pos
            break
        end
    end
    $cursor_pos = new_pos
end

def move_cursor_next(num_lines)
    current_column = 1
    new_pos = $content_buffer.length

    # Find current cursor position relative to the current line's length.
    (0...$cursor_pos).reverse_each do |seek_pos|
        if ($content_buffer[seek_pos] == "\n")
            break
        end

        current_column += 1
    end

    new_line_start = $content_buffer.length
    new_line_width = 0
    newline_counter = 0

    # Find the location and length of the new line.
    ($cursor_pos..$content_buffer.length).each do |seek_pos|
        if (newline_counter == num_lines)
            new_line_width += 1
        end

        if ($content_buffer[seek_pos] == "\n")
            if (newline_counter != num_lines)
                new_line_start = seek_pos
                newline_counter += 1
            else
                break
            end
        end
    end

    # Move cursor to equivalent position in new line if possible.
    new_pos = new_line_start + [current_column, new_line_width].min

    $cursor_pos = new_pos
end

def move_cursor_previous(num_lines)
    first_line_offset = 1
    current_column = 0
    new_line_width = 0
    new_pos = 0

    newline_counter = 0
    # Find current cursor position, start and length of previous line.
    (0...$cursor_pos).reverse_each do |seek_pos|
        if (newline_counter == 0)
            current_column += 1
        elsif (newline_counter == num_lines)
            new_line_width += 1
        end

        if ($content_buffer[seek_pos] == "\n")

            if (newline_counter != num_lines)
                newline_counter += 1
            else
                first_line_offset = 0
                new_pos = seek_pos
                break
            end
        end
    end

    if (newline_counter == num_lines)
        if (new_pos == 0)
            new_pos -= 1
        end
        new_pos += [current_column, new_line_width + first_line_offset].min
    end
    $cursor_pos = new_pos
end

# Text rendering

def redraw_content
    term_size = Readline.get_screen_size() # [0] = height, [1] = width
    display_content = []

    display_content_start = 0
    begin
        newline_counter = 0
        (0..$cursor_pos).reverse_each do |seek_pos|
            if ($content_buffer[seek_pos-1] == "\n")
                newline_counter += 1
                if (newline_counter > term_size[0]/2)
                    display_content_start = seek_pos
                    break
                end
            end
        end
    end

    # Take content_buffer and format it in display_content ready for being displayed.
    begin
        line_counter = 0   # Used to track content size and ensure that it
        column_counter = 0 # Fits into the terminal width and height.
        display_content = []

        ($content_buffer.drop(display_content_start) + [' ']).each.with_index do |char, index|
            display_content.append('')
            column_counter += 1

            # Handle line wrapping
            if column_counter == term_size[1]
                line_counter += 1
                column_counter = 0
                if (line_counter >= term_size[0])
                    display_content[index] = ' '
                    break
                end
                if char != "\n"
                    display_content[index] += CHAR_VISUAL_NEWLINE
                end
            end

            # Substitute characters when necessary
            case char
            when "\n"
                line_counter += 1
                column_counter = 0
                if (line_counter >= term_size[0])
                    display_content[index] = ' '
                    break
                end
                display_content[index] += CHAR_VISUAL_NEWLINE
            else
                display_content[index] += char
            end
        end
    end

    buf_print(ANSI_HOME)

    # Display the generated content of the output buffer.
    display_content.each.with_index do |char, index|
        cursor_is_here = (index == $cursor_pos - display_content_start)
        color_changed = false

        # Highlighting
        if (cursor_is_here)
            buf_print(ANSI_COLOR_REVERSE)
            color_changed = true
        end
        if (char =~ /[[:punct:]&&[^_]]/)
            buf_print(ANSI_COLOR_HIGHLIGHT)
            color_changed = true
        end

        # Display character
        if (char == CHAR_VISUAL_NEWLINE)
            buf_print(" #{ANSI_CLEAR_TO_LINE_END}#{ANSI_CURSOR_BACK}")
        end        
        buf_print(char)

        # Reset highlighting
        if (color_changed)
            buf_print(ANSI_COLOR_NORMAL)
        end
    end

    buf_print(ANSI_CLEAR_REMAINING)
end

# Main loop

STDIN.raw do
    print(ANSI_CURSOR_HIDE)
    exit_flag = 0
    stdinc = ''
    while (exit_flag == 0) do
        redraw_content()
        buf_flush()

        stdinc = STDIN.getc
        term_height = Readline.get_screen_size()[0]

        if ($escaped_input)
            case stdinc
            when 'v'
                move_cursor_previous(term_height/2)
            end

            $escaped_input = false
        else
            case stdinc
            when CHAR_CTRL_A
                move_cursor_beginning()
            when CHAR_CTRL_B
                move_cursor_back()
            when CHAR_CTRL_C
                exit_flag = 1
            when CHAR_CTRL_E
                move_cursor_end()
            when CHAR_CTRL_F
                move_cursor_forward()
            when CHAR_CTRL_N
                move_cursor_next(1)
            when CHAR_CTRL_P
                move_cursor_previous(1)
            when CHAR_CTRL_V
                move_cursor_next(term_height/2)
            when CHAR_CTRL_X
                write_content_to_file()
            when CHAR_CTRL_FSLASH
                content_undo()
            when CHAR_DELETE
                delete_char($cursor_pos-1)
                move_cursor_back()
            else
                process_char(stdinc)
            end
        end

        $cursor_pos = $cursor_pos.clamp(0, $content_buffer.length)
    end

    print(ANSI_CURSOR_SHOW)
end
