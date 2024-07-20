# Blink the three LEDs in a counting pattern.

from amaranth import Elaboratable, Signal, Module
from amaranth_boards.orangecrab_r0_2 import OrangeCrabR0_2_85FPlatform


class DramTest(Elaboratable):
    def __init__(self):
        self.count = Signal(32, reset=0)

    def elaborate(self, platform):
        m = Module()

        m.d.sync += self.count.eq(self.count + 1)
        rgb = platform.request('rgb_led', 0)
        button = platform.request('button', 0)
        program = platform.request('program', 0)

        red_led = rgb.r
        green_led = rgb.g
        blue_led = rgb.b

        m.d.comb += [
            program.o.eq(button.i),
            red_led.o.eq(0),
            green_led.o.eq(0),
            blue_led.o.eq(self.count[25]),
        ]

        return m


if __name__ == "__main__":
    platform = OrangeCrabR0_2_85FPlatform()
    platform.build(DramTest(), do_program=True)
