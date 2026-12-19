# A tiny operating system written in Quill: boots on bare x86_64 hardware (or QEMU),
# draws a title bar on the VGA screen and runs a small shell. Type on the keyboard or,
# with `quill boot`, in this terminal (the serial console).
#
#   quill boot examples/kernel/main.ql          # serial console in this terminal
#   quill boot examples/kernel/main.ql --gui    # the VGA screen in a window
#   quill build --target x86_64-bare examples/kernel/main.ql --iso   # a bootable .iso
bring std.bare
bring std.console

class Shell:
    count: int

    def init(self):
        self.count = 0

    def banner(self):
        Screen.clear()
        bar = Screen.colour(15, 1)
        Screen.fill(0, 0, Screen.WIDTH(), 1, 32, bar)
        Screen.text(2, 0, "QuillOS", Screen.colour(14, 1))
        Screen.text(12, 0, "a kernel written in Quill", bar)
        Screen.cursor(0, 2)
        mb = Cpu.memory() / (1024 * 1024)
        print("QuillOS booted with", mb, "MiB of RAM. Type help.")

    def run(self):
        self.banner()
        while true:
            Console.write("quill> ")
            line = Console.readLine()
            if line == null:
                return
            cmd = line.trim()
            if cmd == "":
                continue
            self.count += 1
            if not self.execute(cmd):
                return

    # false when the shell should stop
    def execute(self, cmd: str) -> bool:
        words = cmd.split(" ")
        name = words[0]
        if name == "help":
            print("help  echo TEXT  mem  ticks  fib N  colours  history  clear  reboot  halt")
        elif name == "echo":
            print(cmd.substring(5, cmd.length()))
        elif name == "mem":
            print("RAM:", Cpu.memory() / 1024, "KiB, heap:", Cpu.heapSize() / 1024, "KiB")
        elif name == "ticks":
            print("cycles since power on:", Cpu.ticks())
        elif name == "fib":
            n = 20
            if len(words) > 1:
                n = words[1].toInt()
            print("fib(" + str(n) + ") =", Shell.fib(n))
        elif name == "colours":
            for c in range(16):
                Screen.fill(c * 5, 24, 5, 1, 219, Screen.colour(c, 0))
            print("colour bar drawn on the bottom row")
        elif name == "history":
            print(self.count, "commands so far")
        elif name == "clear":
            self.banner()
        elif name == "reboot":
            Cpu.reboot()
        elif name == "halt":
            print("bye")
            return false
        else:
            print("unknown command:", name, "(try help)")
        return true

    static def fib(n: int) -> int:
        a = 0
        b = 1
        for i in range(n):
            t = a + b
            a = b
            b = t
        return a

class Main:
    static def main():
        new Shell().run()
