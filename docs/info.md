<!---
This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.
-->

## How it works

A bubble drifts around a 640x480 VGA screen, bouncing off the edges and gently bobbing up and down.
A VGA sync generator supplies the pixel coordinates, and a position counter updates once per frame.
The bubble is drawn as an octagon (using only adds, compares and shifts, so no multipliers are needed),
with a white rim, a lighter body and a small highlight, over a blue-to-cyan gradient background.

## How to test

Connect a Tiny VGA PMOD to the outputs and plug in a VGA monitor. Set the clock to 25.175 MHz and release reset.
The bubble should appear and start moving.

## External hardware

Tiny VGA PMOD on the dedicated outputs (uo_out).
