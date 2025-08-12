#!/usr/bin/env ruby

require 'io/console'

CHAR_CTRL_C = 3.chr

STDIN.raw do
    while (char = STDIN.getc) != CHAR_CTRL_C
        puts "You pressed: #{char.ord}\r"
    end
end
