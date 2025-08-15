# ocean

Opensauce's Custom Emacs AlterNative

### What is this?

`ocean` is a work-in-progress attempt at implementing a minimal, opinionated Emacs-like CLI text editor in Ruby.

It was created out of a desire to have an experience similar to my prior GNU Emacs configuration, but in a minimal form-factor.

`ocean` is developed with the following principles in mind:

- Codebase is restricted to only a single, easily readable file (excluding development tools).
- No external dependencies except for Ruby itself.
- Only add the minimum functionality required for productivity.
- Zero configuration.
- [Keep It Simple, Stupid](https://www.geeksforgeeks.org/software-engineering/kiss-principle-in-software-development/).

### Why was it made?

I'd been a pretty happy user of GNU Emacs for about 9 months, when I suddenly had the realization that most of my quite large Emacs configuration was just simplifying or disabling default behaviour, and that I wasn't using 99% of GNU Emacs's functionality. After making this realization, I started looking for Emacs-like alternatives, but I didn't feel like any of them quite fit my preferences.

When searching for alternatives, the closest I got to what I was looking for was `mg`, but there were some behavioural quirks and missing features that I decided I couldn't deal with, and the fragmentation of that project's codebase was something I'd rather live without.

Given that my needs for a text editor are quite simple (basic CLI editor, Emacs gestures, *very* basic highlighting, not much else), I decided that the optimal solution was to simply write my own editor from the ground up which behaves exactly as I want out of the box; No configuration fiddling or source code patches necessary.
