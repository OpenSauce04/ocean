#!/usr/bin/env ruby

# Copyright (c) 2025 Daniel Bradbury
# SPDX-License-Identifier: BSD-2-Clause

# ========================================================================
# Requires
# ========================================================================

require 'fileutils'
require 'io/console'
require 'readline'

# ========================================================================
# Constants
# ========================================================================

OCEAN_VERSION = "0.1"

## ANSI escape sequences

ANSI_CLEAR_ALL = "\e[2J\e[f"
ANSI_CLEAR_REMAINING = "\e[0J"
ANSI_CLEAR_TO_LINE_END = "\e[0K"
ANSI_COLOR_HIGHLIGHT = "\e[96m"
ANSI_COLOR_NORMAL = "\e[0m"
ANSI_COLOR_WARN = "\e[31m"
ANSI_COLOR_REVERSE = "\e[7m"
ANSI_COLOR_STATUSBAR = "\e[40m\e[37m"
ANSI_CURSOR_BACK = "\e[1D"
ANSI_CURSOR_BOTTOM_LEFT = "\e[999;1H"
ANSI_CURSOR_HIDE = "\e[?25l"
ANSI_CURSOR_SHOW = "\e[?25h"
ANSI_CURSOR_HOME = "\e[H"

## Special character codes

CHAR_CTRL_SPACE = 0.chr
CHAR_CTRL_A = 1.chr
CHAR_CTRL_B = 2.chr
CHAR_CTRL_C = 3.chr
CHAR_CTRL_D = 4.chr
CHAR_CTRL_E = 5.chr
CHAR_CTRL_F = 6.chr
CHAR_CTRL_G = 7.chr
CHAR_CTRL_N = 14.chr
CHAR_CTRL_O = 15.chr
CHAR_CTRL_P = 16.chr
CHAR_CTRL_S = 19.chr
CHAR_CTRL_V = 22.chr
CHAR_CTRL_W = 23.chr
CHAR_CTRL_X = 24.chr
CHAR_CTRL_Y = 25.chr
CHAR_CTRL_FSLASH = 31.chr
CHAR_DELETE = 127.chr
CHAR_NEWLINE = "\r\n"
# Special catch-all newline used for rendering displayed text
CHAR_VISUAL_NEWLINE = (' ' + ANSI_COLOR_NORMAL + ANSI_CLEAR_TO_LINE_END + ANSI_CURSOR_BACK + CHAR_NEWLINE)

## Character prefixes

PREFIX_VISUAL_LINE_BREAK = "VLB" # Indicates a rendered visual line break at the location of a character
PREFIX_VISUAL_LINE_BREAK_NO_NEWLINE = "VLN" # Indicates a rendered visual line break with no newline

# ========================================================================
# Data Classes
# ========================================================================

class Content
    attr_accessor :buffer, :buffer_history, :filename
    def initialize(filename = nil)
        @buffer = []
        @buffer_history = []
        @filename = filename

        if (not @filename.nil?)
            @buffer = []

            if (not File.exist?(@filename))
                return
            end

            # Before loading into @buffer, strip carriage returns.
            tmp_buffer = File.read(@filename).chars
            tmp_buffer.each do |char|
                if (char != "\r")
                    @buffer.append(char)
                end
            end
        end
    end
end

class Cursor
    attr_accessor :line, :line_history, :mark, :position, :position_history, :target_column
    def initialize
        @line = 1
        @line_history = []
        @mark = -1
        @position = 0
        @position_history = []
        @target_column = 0
    end
end

class TermIO
    attr_accessor :copy_buffer, :is_input_escaped, :output_buffer, :size
    def initialize
        @copy_buffer = []
        @is_input_escaped = false
        @output_buffer = ""
        @size = {}
    end
end

# TODO: Use the classes without global values
$content = Content.new(ARGV[0])
$cursor = Cursor.new
$termio = TermIO.new

# ========================================================================
# Output handling
# ========================================================================

def buf_print(input)
    $termio.output_buffer << input
end

def buf_flush
    print($termio.output_buffer)
    STDOUT.flush()
    $termio.output_buffer = ""
end

# ========================================================================
# Content Handling Functions
# ========================================================================

def process_char(char)
    if (char == "\e")
        $termio.is_input_escaped = true
        return false
    end

    clear_cursor_mark()

    case char
    when "\r"
        char = "\n"
    when "\t"
        4.times do
            $content.buffer.insert($cursor.position, " ")
            move_cursor_forward()
        end
        return true
    end

    valid_characters_regex = /[[:print:]|[\n]]/

    if char =~ valid_characters_regex
        $content.buffer.insert($cursor.position, char)
        move_cursor_forward()
        return true
    end
    return false
end

def process_backspace
    if ($cursor.mark != -1)
        if $cursor.mark > $cursor.position # Cursor is behind mark
            delete_index = $cursor.mark - 1
            delete_iterations = $cursor.mark - $cursor.position
            delete_iterations.times do |i|
                delete_char(delete_index - i)
            end
        else # Cursor is ahead of mark
            delete_index = $cursor.position - 1
            delete_iterations = $cursor.position - $cursor.mark
            delete_iterations.times do |i|
                move_cursor_back()
                delete_char(delete_index - i)
            end
        end
    else
        if ($cursor.position == 0)
            return false
        end
        move_cursor_back()
        delete_char($cursor.position)
    end

    clear_cursor_mark()
    return true
end

def delete_char(position)
    $content.buffer.delete_at(position)
end

def push_to_history
    $content.buffer_history.append($content.buffer[0..-1])
    $cursor.line_history.append($cursor.line)
    $cursor.position_history.append($cursor.position)
end

def drop_latest_history
    $content.buffer_history.pop
    $cursor.line_history.pop
    $cursor.position_history.pop
end

def content_undo
    unless ($content.buffer_history.empty?)
        $content.buffer = $content.buffer_history.pop
        $cursor.line = $cursor.line_history.pop
        $cursor.position = $cursor.position_history.pop
    end
end

def write_content_to_file
    unless ($content.filename.nil?)
        if (not File.exist?($content.filename))
            FileUtils.touch($content.filename)
        end
        File.write($content.filename, $content.buffer.join())
    end
end

def copy_marked_content
    unless ($cursor.mark == -1)
        copy_index = 0
        copy_iterations = 0
        if $cursor.mark < $cursor.position
            copy_index = $cursor.mark
            copy_iterations = $cursor.position - $cursor.mark
        else
            copy_index = $cursor.position
            copy_iterations = $cursor.mark - $cursor.position
        end

        $termio.copy_buffer = []
        copy_iterations.times do |i|
            $termio.copy_buffer.append($content.buffer[copy_index + i])
        end
    end
end

def paste_copied_content
    $termio.copy_buffer.each do |char|
        process_char(char)
    end
end

# ========================================================================
# Cursor Control Functions
# ========================================================================

def move_cursor_back
    clear_cursor_target_column()
    $cursor.position -= 1
    if ($content.buffer[$cursor.position] == "\n")
        $cursor.line -= 1
    end
end

def move_cursor_forward
    clear_cursor_target_column()
    if ($content.buffer[$cursor.position] == "\n")
        $cursor.line += 1
    end
    $cursor.position += 1
end

def move_cursor_beginning
    clear_cursor_target_column()
    new_pos = 0
    (0...$cursor.position).reverse_each do |seek_pos|
        if ($content.buffer[seek_pos] == "\n")
            new_pos = seek_pos+1
            break
        end
    end
    $cursor.position = new_pos
end

def move_cursor_end
    clear_cursor_target_column()
    new_pos = $content.buffer.length
    ($cursor.position..$content.buffer.length).each do |seek_pos|
        if ($content.buffer[seek_pos] == "\n")
            new_pos = seek_pos
            break
        end
    end
    $cursor.position = new_pos
end

def move_cursor_next(num_lines)
    current_column = 1
    new_pos = 0

    # Find current cursor position relative to the current line's length.
    (0...$cursor.position).reverse_each do |seek_pos|
        if ($content.buffer[seek_pos] == "\n")
            break
        end
        current_column += 1
    end

    $cursor.target_column = [$cursor.target_column, current_column].max

    new_line_start = -1
    new_line_width = 0
    newline_counter = 0

    # Find the location and length of the new line.
    ($cursor.position..$content.buffer.length).each do |seek_pos|
        new_line_width += 1

        if ($content.buffer[seek_pos] == "\n")
            if (newline_counter != num_lines)
                new_line_start = seek_pos
                new_line_width = 0
                newline_counter += 1
            else
                break
            end
        end
    end

    if (new_line_start == -1)
        # If and only if we were on the last line before this function was called,
        # new_line_start will be set to -1 here, indicating that it was never set.
        return
    end

    # Move cursor to equivalent position (or close) in the new line.
    new_pos = new_line_start + [$cursor.target_column, new_line_width].min
    $cursor.position = new_pos

    $cursor.line += newline_counter
end

def move_cursor_previous(num_lines)
    current_column = 0
    new_line_width = -1
    new_pos = 0

    newline_counter = 0
    # Find current cursor position, start and length of previous line.
    (0...$cursor.position).reverse_each do |seek_pos|
        if (newline_counter == 0)
            current_column += 1
        else
            if (new_line_width == -1)
                new_line_width = 0
            end
            new_line_width += 1
        end

        if ($content.buffer[seek_pos] == "\n")
            if (newline_counter == num_lines)
                new_pos = seek_pos
                break
            end

            newline_counter += 1
            new_line_width = 0
        end
    end

    if (new_line_width == -1)
        # If and only if we were on the first line before this function
        # was called, new_line_width will be set to -1 here, indicating
        # that it was never set, so set it now.
        new_line_width = $cursor.position
    elsif (new_pos == 0)
        # We didn't start on the first line like above, but we moved *to* it,
        # so correct for the first line not having a preceding \n.
        # TODO: Make this code obsolete, it's gross.
        new_pos -= 1
        new_line_width += 1
    end

    $cursor.target_column = [$cursor.target_column, current_column].max

    # Move cursor to equivalent position (or close) in the new line.
    new_pos += [$cursor.target_column, new_line_width].min
    $cursor.position = new_pos

    $cursor.line -= newline_counter
end

def clear_cursor_mark
    $cursor.mark = -1
end

def set_cursor_mark
    $cursor.mark = $cursor.position
end

def clear_cursor_target_column
    $cursor.target_column = 0
end

# ========================================================================
# Text Rendering Functions
# ========================================================================

def update_term_size
    screen_size_raw = Readline.get_screen_size() # [0] = height, [1] = width
    $termio.size = {:width => screen_size_raw[1], :height => screen_size_raw[0]-1}
end

def get_mem_usage_mib
    if (RUBY_PLATFORM =~ /linux|darwin|freebsd|openbsd|netbsd/)
        # This line sucks. Too bad!
        return format('%.3f', (`ps -o rss= -p #{Process.pid} 2>/dev/null`).strip.to_i / 1024.0)
    else
        return "unknown"
    end
end

def redraw
    display_content = []

    display_content_start = 0
    proc do
        newline_counter = 0
        (0..$cursor.position).reverse_each do |seek_pos|
            if ($content.buffer[seek_pos-1] == "\n")
                newline_counter += 1
                if (newline_counter > $termio.size[:height]/2)
                    display_content_start = seek_pos
                    break
                end
            end
        end
    end.call

    # Take content_buffer and format it in display_content ready for being displayed.
    proc do
        line_counter = 0   # Used to track content size and ensure that it
        column_counter = 0 # Fits into the terminal width and height.
        display_content = []

        ($content.buffer.drop(display_content_start) + [' ']).each.with_index do |char, index|
            display_content.append('')

            # Handle line wrapping
            if (column_counter == $termio.size[:width]-1)
                if (line_counter >= $termio.size[:height])
                    display_content[index] = PREFIX_VISUAL_LINE_BREAK_NO_NEWLINE
                    break
                end

                unless (char == "\n") # We do this later anyway, so don't do it twice
                    line_counter += 1
                    column_counter = 0
                    display_content[index] += PREFIX_VISUAL_LINE_BREAK
                end
            end

            # Substitute characters when necessary
            case char
            when "\n"
                line_counter += 1
                column_counter = -1
                if (line_counter >= $termio.size[:height])
                    display_content[index] = ' '
                    break
                end
                display_content[index] += CHAR_VISUAL_NEWLINE
            when "\t"
                display_content[index] += '    '
            else
                display_content[index] += char
            end

            column_counter += 1
        end
    end.call

    buf_print(ANSI_CURSOR_HOME)

    # Display the generated content of the output buffer.
    display_content.each.with_index do |char, index|
        real_index = index + display_content_start

        cursor_is_here = (real_index == $cursor.position)
        color_changed = false
        color_override = false

        # Cursor highlighting
        if (cursor_is_here || (
                $cursor.mark != -1 && (
                    (real_index >= $cursor.mark && $cursor.position > real_index) ||
                    (real_index < $cursor.mark && $cursor.position <= real_index)
                )
            ))
            buf_print(ANSI_COLOR_REVERSE)
            color_changed = true
        end

        # Character prefix handling
        proc do
            consume_prefix = ->(prefix, content, override_color) {
                if (char.start_with? prefix)
                    buf_print(content)
                    char.sub!(prefix, '')
                    color_changed = true
                    color_override = override_color
                end
            }
            consume_prefix.call(PREFIX_VISUAL_LINE_BREAK, (ANSI_COLOR_WARN + '\\' + CHAR_NEWLINE), true)
            consume_prefix.call(PREFIX_VISUAL_LINE_BREAK_NO_NEWLINE, (ANSI_COLOR_WARN + '\\'), true)
        end.call

        # Symbol highlighting
        if (char =~ /^[[:punct:]&&[^_]]$/ && !color_override)
            buf_print(ANSI_COLOR_HIGHLIGHT)
            color_changed = true
        end

        # Display character
        buf_print(char)

        # Reset highlighting
        if (color_changed)
            buf_print(ANSI_COLOR_NORMAL)
        end
    end

    buf_print(ANSI_CLEAR_REMAINING)

    # Draw the status bar
    proc do
        filename_string = File.basename($content.filename) rescue "N/A"
        version_string = "ocean " + OCEAN_VERSION
        mem_string = "Mem:#{get_mem_usage_mib}MiB"
        line_string = "Line:#{$cursor.line}"
        pos_percentage = ($cursor.position*100)/$content.buffer.length rescue "0"
        pos_string = "Pos:#{pos_percentage}%"

        buf_print(ANSI_CURSOR_BOTTOM_LEFT + ANSI_COLOR_STATUSBAR)
        buf_print(filename_string)
        buf_print(("#{mem_string}  #{line_string}  #{pos_string}    #{version_string}")
                  .rjust($termio.size[:width])[filename_string.length..-1])
        buf_print(ANSI_COLOR_NORMAL)
    end.call
end

# ========================================================================
# Main Loop
# ========================================================================

STDIN.raw do
    print(ANSI_CURSOR_HIDE)
    exit_flag = 0
    stdinc = ''

    while (exit_flag == 0) do
        update_term_size()
        redraw()
        buf_flush()

        stdinc = STDIN.getc

        if ($termio.is_input_escaped)
            case stdinc
            when 'v'
                move_cursor_previous($termio.size[:height]/2)
            when 'w'
                copy_marked_content()
                clear_cursor_mark()
            when ' '
                push_to_history()
                process_char("\t")
            end

            $termio.is_input_escaped = false
        else
            case stdinc
            when CHAR_CTRL_SPACE
                set_cursor_mark()
            when CHAR_CTRL_A
                move_cursor_beginning()
            when CHAR_CTRL_B
                move_cursor_back()
            when CHAR_CTRL_C
                exit_flag = 1
            when CHAR_CTRL_D
              unless ($cursor.position == $content.buffer.length)
                push_to_history()
                delete_char($cursor.position)
              end
            when CHAR_CTRL_E
                move_cursor_end()
            when CHAR_CTRL_F
                move_cursor_forward()
            when CHAR_CTRL_G
                clear_cursor_mark()
            when CHAR_CTRL_N
                move_cursor_next(1)
            when CHAR_CTRL_O
                push_to_history()
                process_char("\n")
                move_cursor_back()
            when CHAR_CTRL_P
                move_cursor_previous(1)
            when CHAR_CTRL_V
                move_cursor_next($termio.size[:height]/2)
            when CHAR_CTRL_W
                push_to_history()
                copy_marked_content()
                process_backspace()
            when CHAR_CTRL_X
                write_content_to_file()
            when CHAR_CTRL_Y
                push_to_history()
                paste_copied_content()
                clear_cursor_mark()
            when CHAR_CTRL_FSLASH
                content_undo()
            when CHAR_DELETE
                push_to_history()
                result = process_backspace()
                if (result == false) # Backspace wasn't consumed
                    drop_latest_history()
                end
            else
                push_to_history()
                result = process_char(stdinc)
                if (result == false) # Input wasn't consumed
                    drop_latest_history()
                end
            end
        end
        $cursor.position = $cursor.position.clamp(0, $content.buffer.length)
    end

    print(ANSI_CURSOR_SHOW)
end
