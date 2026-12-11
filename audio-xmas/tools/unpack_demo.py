"""Invoke the bundled Imploder routine in a bounded 68000 memory image."""

from cpu import load_seg


def unpack(cpu, demo_data, explode_data):
    demo = load_seg(cpu, demo_data, 0x10000)
    explode = load_seg(cpu, explode_data, 0x700000)[0]
    # The stub passes its inline parameters via the JSR return address.
    packed_params = demo[0].base + 0x1c
    exec_base = 0x600000
    cpu.put(4, exec_base)
    cpu.load(exec_base - 0xd2, b"\x4e\x75")  # FreeMem
    # Invoke the unpacker with scratch space, without entering the game.
    success = cpu.call(explode.base + 0x28c, a5=packed_params, a4=0x6e0000,
                       n=100_000_000, trace=True)
    if success != 1:
        print("Unpacker did not return", {name: hex(cpu.get(name))
              for name in ("pc", "a0", "a1", "a2", "a3", "a4", "a5", "sp")})
        print([hex(a) for a in cpu.traced(50)])
        raise ValueError("No completed executable")
