#!/usr/bin/env python3
"""Unit tests for fastboot_rawusb.py / build_overflow_payload.py (no hardware).

Run with either the rawusb venv python (pyusb installed) or the system python
(pyusb missing -> module imports with USB_AVAILABLE=False and the pure protocol
tests still cover everything):
  root\\tools\\rawusb_venv\\Scripts\\python.exe -m unittest -v test_fastboot_rawusb
  python -m unittest -v test_fastboot_rawusb
"""
from __future__ import annotations

import io
import json
import sys
import tempfile
import unittest
from collections import deque
from contextlib import redirect_stdout
from pathlib import Path

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import build_overflow_payload as bop  # noqa: E402
import fastboot_rawusb as fb  # noqa: E402


# --------------------------------------------------------------------------
# Fake USB endpoints
# --------------------------------------------------------------------------
class FakeOut:
    def __init__(self, short_by: int = 0):
        self.writes: list[bytes] = []
        self.short_by = short_by

    def write(self, data, timeout=None):
        data = bytes(data)
        self.writes.append(data)
        return max(0, len(data) - self.short_by)


class FakeIn:
    """Pops canned bulk-IN packets; empty queue behaves like a USB timeout."""

    def __init__(self, packets=()):
        self.packets: deque[bytes] = deque(bytes(p) for p in packets)

    def read(self, size, timeout=None):
        if not self.packets:
            raise TimeoutError("no more IN packets")
        pkt = self.packets.popleft()
        if len(pkt) > size:
            self.packets.appendleft(pkt[size:])
            return pkt[:size]
        return pkt


def make_proto(packets=()):
    out = FakeOut()
    inp = FakeIn(packets)
    proto = fb.FastbootProtocol(out, inp)
    proto.echo_info = False
    return proto, out, inp


# --------------------------------------------------------------------------
# Pure protocol helpers
# --------------------------------------------------------------------------
class TestPacketHelpers(unittest.TestCase):
    def test_encode_packet_and_decode_packet_roundtrip(self):
        pkt = fb.encode_packet("OKAY", b"value")
        self.assertEqual(pkt, b"OKAYvalue")
        self.assertEqual(fb.decode_packet(pkt), (b"OKAY", b"value"))
        self.assertEqual(fb.decode_packet(b"OKAY"), (b"OKAY", b""))

    def test_encode_packet_accepts_str_payload_and_bytes_tag(self):
        self.assertEqual(fb.encode_packet(b"INFO", "hello"), b"INFOhello")

    def test_encode_packet_rejects_bad_tag(self):
        with self.assertRaises(ValueError):
            fb.encode_packet("OK", b"")
        with self.assertRaises(ValueError):
            fb.encode_packet("OKAY!", b"")

    def test_decode_packet_rejects_short_packet(self):
        with self.assertRaises(ValueError):
            fb.decode_packet(b"OKA")

    def test_encode_command_str_and_bytes(self):
        self.assertEqual(fb.encode_command("getvar:all"), b"getvar:all")
        self.assertEqual(fb.encode_command(b"oem device-info"), b"oem device-info")

    def test_encode_command_rejects_empty_long_nul(self):
        with self.assertRaises(ValueError):
            fb.encode_command("")
        with self.assertRaises(ValueError):
            fb.encode_command("x" * (fb.MAX_COMMAND_LEN + 1))
        with self.assertRaises(ValueError):
            fb.encode_command(b"getvar:all\x00")
        # exactly at the limit is accepted
        self.assertEqual(len(fb.encode_command("x" * fb.MAX_COMMAND_LEN)), fb.MAX_COMMAND_LEN)

    def test_parse_info_line_splits_last_colon_and_strips_nul(self):
        self.assertEqual(fb.parse_info_line(b"max-download-size:804263936\0"),
                         ("max-download-size", "804263936"))
        self.assertEqual(fb.parse_info_line(b"partition-size:fsg: 0xA00000\0"),
                         ("partition-size:fsg", "0xA00000"))
        self.assertEqual(fb.parse_info_line(b"version-baseband:"),
                         ("version-baseband", ""))
        self.assertEqual(fb.parse_info_line(b"subscription"), ("subscription", ""))

    def test_parse_getvar_lines_skips_empty(self):
        lines = [b"model-name:juniper\0", b"\0", b"  ", b"unlocked:no\0"]
        self.assertEqual(fb.parse_getvar_lines(lines),
                         [("model-name", "juniper"), ("unlocked", "no")])

    def test_parse_upload_header_update_data(self):
        hdr = b"UPLOAD_DATA_00100000_bl_log.bin".ljust(64, b"\0")
        self.assertEqual(fb.parse_upload_header(hdr), (0x100000, "bl_log.bin"))
        hdr2 = b"UPLOAD_DATA_00008005_kern_log.bin\0" + b"\0" * 30
        self.assertEqual(fb.parse_upload_header(hdr2), (0x8005, "kern_log.bin"))

    def test_parse_upload_header_data_tag(self):
        self.assertEqual(fb.parse_upload_header(b"DATA00000010"), (0x10, None))
        self.assertEqual(fb.parse_upload_header(b"DATA00100000" + b"\0" * 53),
                         (0x100000, None))

    def test_parse_upload_header_rejects_other(self):
        self.assertIsNone(fb.parse_upload_header(b"OKAY"))
        self.assertIsNone(fb.parse_upload_header(b"OKAYvalue"))
        self.assertIsNone(fb.parse_upload_header(b"FAILmagic not match."))
        self.assertIsNone(fb.parse_upload_header(b"INFOmodel-name:juniper"))
        self.assertIsNone(fb.parse_upload_header(b"DATAxyz12345"))
        self.assertIsNone(fb.parse_upload_header(b"DATA0000001"))  # 11 bytes, too short

    def test_parse_upload_header_empty_or_blank_filename(self):
        # no filename at all does not match the header grammar
        self.assertIsNone(fb.parse_upload_header(b"UPLOAD_DATA_00000010_\0".ljust(64, b"\0")))
        with self.assertRaises(ValueError):
            fb.parse_upload_header(b"UPLOAD_DATA_00000010_ \0".ljust(64, b"\0"))

    def test_safe_filename(self):
        self.assertEqual(fb._safe_filename("bl_log.bin"), "bl_log.bin")
        self.assertEqual(fb._safe_filename("../../evil.bin"), "evil.bin")
        self.assertEqual(fb._safe_filename("..\\..\\x y.bin"), "x_y.bin")
        self.assertEqual(fb._safe_filename("...", default="dump.bin"), "dump.bin")


class TestPatchHelpers(unittest.TestCase):
    def test_parse_patch_spec_hex_and_decimal(self):
        self.assertEqual(fb.parse_patch_spec("0x100000:deadBEEF"), (0x100000, b"\xde\xad\xbe\xef"))
        self.assertEqual(fb.parse_patch_spec("16:4142 43"), (16, b"ABC"))
        self.assertEqual(fb.parse_patch_spec("0x10:0x00ff"), (16, b"\x00\xff"))

    def test_parse_patch_spec_errors(self):
        for bad in ["0x10", "0x10:", "0x10:abc", "0x10:zz", "-1:00", ":-1"]:
            with self.assertRaises(ValueError, msg=bad):
                fb.parse_patch_spec(bad)

    def test_apply_patches_later_wins(self):
        buf = bytearray(b"0123456789")
        fb.apply_patches(buf, [(2, b"AA"), (8, b"BB"), (1, b"CCC")])
        self.assertEqual(bytes(buf), b"0CCC4567BB")
        # overlap: second patch overwrites first
        buf = bytearray(b"0123456789")
        fb.apply_patches(buf, [(2, b"AAAA"), (3, b"X")])
        self.assertEqual(bytes(buf), b"01AXAA6789")

    def test_apply_patches_out_of_range_or_negative(self):
        buf = bytearray(b"0123456789")
        with self.assertRaises(ValueError):
            fb.apply_patches(buf, [(8, b"ABCD")])
        with self.assertRaises(ValueError):
            fb.apply_patches(buf, [(-1, b"A")])
        # exact end is allowed
        fb.apply_patches(buf, [(9, b"Z")])
        self.assertEqual(buf[9:], b"Z")

    def test_apply_patches_none_is_noop(self):
        buf = bytearray(b"abc")
        self.assertIs(fb.apply_patches(buf, None), buf)
        self.assertEqual(bytes(buf), b"abc")


class TestOverflowBuffer(unittest.TestCase):
    def test_build_overflow_buffer_fill(self):
        cmd = b"getvar:max-download-size"
        size = 0x100010
        buf = fb.build_overflow_buffer(cmd=cmd, size=size, fill=0x41)
        self.assertEqual(len(buf), size)
        self.assertEqual(buf[:len(cmd)], cmd)
        self.assertEqual(buf[len(cmd):], b"\x41" * (size - len(cmd)))

    def test_build_overflow_buffer_str_cmd_and_default_fill(self):
        buf = fb.build_overflow_buffer(cmd="getvar:all", size=0x100001)
        self.assertEqual(buf[:10], b"getvar:all")
        self.assertEqual(buf[10], 0x41)
        self.assertEqual(len(buf), 0x100001)

    def test_build_overflow_buffer_size_bounds(self):
        for bad in (0, 0x100000, 0x1000000 + 1, 0x2000000):
            with self.assertRaises(ValueError, msg=hex(bad)):
                fb.build_overflow_buffer(cmd=b"getvar:all", size=bad)
        # upper bound inclusive, lower bound exclusive
        self.assertEqual(len(fb.build_overflow_buffer(cmd=b"getvar:all", size=0x100001)),
                         0x100001)
        self.assertEqual(len(fb.build_overflow_buffer(cmd=b"getvar:all", size=0x1000000)),
                         0x1000000)

    def test_build_overflow_buffer_rejects_bad_fill_and_cmd(self):
        with self.assertRaises(ValueError):
            fb.build_overflow_buffer(cmd=b"getvar:all", size=0x100001, fill=0x100)
        with self.assertRaises(ValueError):
            fb.build_overflow_buffer(cmd=b"getvar:all", size=0x100001, fill=-1)
        with self.assertRaises(ValueError):
            fb.build_overflow_buffer(cmd=b"A" * 65, size=0x100001)
        with self.assertRaises(ValueError):
            fb.build_overflow_buffer(cmd=None, size=0x100001)
        with self.assertRaises(ValueError):
            fb.build_overflow_buffer(cmd=b"getvar:all", size=None)

    def test_build_overflow_buffer_cmd_exactly_64_allowed(self):
        cmd = b"getvar:" + b"a" * 57
        self.assertEqual(len(cmd), 64)
        buf = fb.build_overflow_buffer(cmd=cmd, size=0x100001, fill=0)
        self.assertEqual(buf[:64], cmd)
        self.assertEqual(buf[64], 0)

    def test_build_overflow_buffer_empty_cmd_all_fill(self):
        buf = fb.build_overflow_buffer(cmd=b"", size=0x100010, fill=0x00)
        self.assertEqual(buf, b"\x00" * 0x100010)

    def test_build_overflow_buffer_payload(self):
        payload = bytes([0x55]) * 0x100010
        buf = fb.build_overflow_buffer(payload=payload)
        self.assertIsInstance(buf, bytes)
        self.assertEqual(buf, payload)
        # explicit matching size accepted, mismatch rejected
        self.assertEqual(fb.build_overflow_buffer(payload=payload, size=0x100010), payload)
        with self.assertRaises(ValueError):
            fb.build_overflow_buffer(payload=payload, size=0x100011)
        with self.assertRaises(ValueError):
            fb.build_overflow_buffer(payload=b"\x00" * 16)

    def test_build_overflow_buffer_payload_and_cmd_conflict(self):
        with self.assertRaises(ValueError):
            fb.build_overflow_buffer(cmd=b"getvar:all", payload=b"\x00" * 0x100010)

    def test_build_overflow_buffer_applies_patches_after_fill(self):
        cmd = b"getvar:all"
        patches = [(0, b"oem device-info"), (0x100000, b"\xde\xad\xbe\xef"),
                   (0x10000C, b"\x01\x02")]
        buf = fb.build_overflow_buffer(cmd=cmd, size=0x100010, fill=0, patches=patches)
        self.assertEqual(buf[:len(b"oem device-info")], b"oem device-info")
        self.assertEqual(buf[len(b"oem device-info"):64], b"\x00" * (64 - len(b"oem device-info")))
        self.assertEqual(buf[0x100000:0x100004], b"\xde\xad\xbe\xef")
        self.assertEqual(buf[0x10000C:0x10000E], b"\x01\x02")
        self.assertEqual(buf[0x10000E:], b"\x00" * 2)

    def test_build_overflow_buffer_patch_out_of_range(self):
        with self.assertRaises(ValueError):
            fb.build_overflow_buffer(cmd=b"getvar:all", size=0x100010, patches=[(0x100010, b"X")])


class TestChunkPlan(unittest.TestCase):
    def test_short_final(self):
        plan = fb.chunk_plan(0x100010, 0x10000)
        self.assertEqual(plan, [0x10000] * 16 + [0x10])
        self.assertEqual(sum(plan), 0x100010)
        self.assertTrue(all(n % fb.MPS == 0 for n in plan[:-1]))
        self.assertEqual(plan[-1] % fb.MPS, 0x10)  # short packet

    def test_exact_multiple_final(self):
        plan = fb.chunk_plan(0x100000, 0x10000)
        self.assertEqual(plan, [0x10000] * 16)
        self.assertEqual(sum(plan), 0x100000)
        self.assertTrue(all(n % fb.MPS == 0 for n in plan))
        self.assertEqual(plan[-1], 0x10000)

    def test_final_below_chunk_but_mps_multiple(self):
        # total 0x1F000, chunk 0x10000 -> [0x10000, 0xF000]; 0xF000 is an exact MPS multiple
        plan = fb.chunk_plan(0x1F000, 0x10000)
        self.assertEqual(plan, [0x10000, 0xF000])
        self.assertEqual(plan[-1] % fb.MPS, 0)

    def test_chunk_size_rounded_down_to_mps(self):
        plan = fb.chunk_plan(0x100010, 1000)
        self.assertEqual(plan[:-1], [512] * (0x100010 // 512))
        self.assertEqual(plan[-1], 0x100010 % 512)
        self.assertTrue(all(n % fb.MPS == 0 for n in plan[:-1]))

    def test_chunk_not_multiple_of_mps_never_leaks_short_nonfinal(self):
        plan = fb.chunk_plan(0x123450, 0x1234)  # 0x1234 = 4660 -> floored to 4608 (0x1200)
        self.assertEqual(plan[:-1], [0x1200] * (0x123450 // 0x1200))
        self.assertTrue(all(n % fb.MPS == 0 for n in plan[:-1]))
        self.assertEqual(sum(plan), 0x123450)
        self.assertLessEqual(plan[-1], 0x1200)

    def test_single_chunk(self):
        self.assertEqual(fb.chunk_plan(0x10, 0x10000), [0x10])
        self.assertEqual(fb.chunk_plan(0x10000, 0x10000), [0x10000])

    def test_invariants_across_sizes(self):
        sizes = [0x100001, 0x100010, 0x100200, 0x123457, 0x200000, 0x1000000]
        chunks = [0x200, 0x12345, 0x10000, 0x40000, 0x100000]
        for size in sizes:
            for chunk in chunks:
                plan = fb.chunk_plan(size, chunk)
                self.assertEqual(sum(plan), size, (hex(size), hex(chunk)))
                self.assertTrue(all(0 < n <= chunk - chunk % fb.MPS for n in plan),
                                (hex(size), hex(chunk), plan[:3], plan[-1]))
                self.assertTrue(all(n % fb.MPS == 0 for n in plan[:-1]),
                                (hex(size), hex(chunk), plan))
                if size % fb.MPS != 0:
                    self.assertNotEqual(plan[-1] % fb.MPS, 0, (hex(size), hex(chunk)))
                else:
                    self.assertEqual(plan[-1] % fb.MPS, 0, (hex(size), hex(chunk)))

    def test_errors(self):
        with self.assertRaises(ValueError):
            fb.chunk_plan(0, 0x10000)
        with self.assertRaises(ValueError):
            fb.chunk_plan(-5, 0x10000)
        with self.assertRaises(ValueError):
            fb.chunk_plan(0x100010, 511)
        with self.assertRaises(ValueError):
            fb.chunk_plan(0x100010, 0)
        with self.assertRaises(ValueError):
            fb.chunk_plan(0x100010, 0x10000, mps=0)

    def test_validate_overflow_transfer(self):
        fb.validate_overflow_transfer(0x100001)
        fb.validate_overflow_transfer(0x100010)
        fb.validate_overflow_transfer(0x1000000 - 1)
        fb.validate_overflow_transfer(0x1000000)  # exact arm length completes by length
        for bad in (0, 0x100000, 0x1000000 + 1, 0x100200, 0x200000):
            with self.assertRaises(ValueError, msg=hex(bad)):
                fb.validate_overflow_transfer(bad)


# --------------------------------------------------------------------------
# Protocol logic over fake endpoints
# --------------------------------------------------------------------------
class TestFastbootProtocolFake(unittest.TestCase):
    def test_send_command_and_read_response(self):
        proto, out, _ = make_proto([b"INFOhello\0", b"OKAYvalue"])
        info: list[bytes] = []
        tag, payload = proto.send_command("getvar:max-download-size", collect_info=info)
        self.assertEqual(out.writes, [b"getvar:max-download-size"])
        self.assertEqual((tag, payload), (b"OKAY", b"value"))
        self.assertEqual(info, [b"hello"])

    def test_send_command_echoes_info_unless_disabled(self):
        proto, _, _ = make_proto([b"INFOhello\0", b"OKAY"])
        buf = io.StringIO()
        proto.echo_info = True
        with redirect_stdout(buf):
            tag, payload = proto.send_command("getvar:x")
        self.assertEqual((tag, payload), (b"OKAY", b""))
        self.assertIn("(bootloader) hello", buf.getvalue())

    def test_read_response_timeout(self):
        proto, _, _ = make_proto([])
        self.assertEqual(proto.read_response(), (b"", b"<timeout>"))

    def test_read_response_returns_short_garbage(self):
        proto, _, _ = make_proto([b"OK"])
        self.assertEqual(proto.read_response(), (b"", b"OK"))

    def test_read_response_text_tag_skipped(self):
        proto, _, _ = make_proto([b"TEXTnote\0", b"FAILnope\0"])
        tag, payload = proto.read_response()
        self.assertEqual(tag, b"FAIL")
        self.assertEqual(payload, b"nope\0")

    def test_send_command_short_write_raises(self):
        out = FakeOut(short_by=1)
        proto = fb.FastbootProtocol(out, FakeIn([b"OKAY"]))
        with self.assertRaises(IOError):
            proto.send_command("getvar:all")

    def test_getvar_single_okay_and_fail(self):
        proto, out, _ = make_proto([b"OKAY804263936"])
        self.assertEqual(proto.getvar("max-download-size"), "804263936")
        self.assertEqual(out.writes, [b"getvar:max-download-size"])

        proto, out, _ = make_proto([b"FAILGetVar Variable Not found\0"])
        result = proto.getvar("nope")
        self.assertIsInstance(result, tuple)
        self.assertIsNone(result[0])
        self.assertEqual(result[1], b"FAIL")
        self.assertTrue(result[2].startswith(b"GetVar Variable Not found"))

    def test_getvar_all_parses_info_lines(self):
        packets = [
            b"INFOsupport-erase-frp:yes\0",
            b"INFOmodel-name:juniper\0",
            b"INFOpartition-size:fsg: 0xA00000\0",
            b"INFOunlocked:no\0",
            b"OKAY",
        ]
        proto, out, _ = make_proto(packets)
        variables, tag, payload = proto.getvar_all(echo_info=False)
        self.assertEqual(out.writes, [b"getvar:all"])
        self.assertEqual(tag, b"OKAY")
        self.assertEqual(payload, b"")
        self.assertEqual(variables, [
            ("support-erase-frp", "yes"),
            ("model-name", "juniper"),
            ("partition-size:fsg", "0xA00000"),
            ("unlocked", "no"),
        ])

    def test_getvar_all_fail_returns_empty_vars(self):
        proto, _, _ = make_proto([b"FAILoops\0"])
        variables, tag, payload = proto.getvar_all(echo_info=False)
        self.assertEqual(variables, [])
        self.assertEqual(tag, b"FAIL")

    def test_download_fake(self):
        data = bytes(range(256)) * 1000  # 256000 bytes < 0x40000 -> one chunk
        proto, out, _ = make_proto([b"DATA", b"OKAY"])
        tag, payload = proto.download(data)
        self.assertEqual((tag, payload), (b"OKAY", b""))
        self.assertEqual(out.writes[0], b"download:%08x" % len(data))
        self.assertEqual(out.writes[1], data)

    def test_download_refused(self):
        proto, _, _ = make_proto([b"FAILno\0"])
        with self.assertRaises(IOError):
            proto.download(b"1234")

    @unittest.skipUnless(fb.USB_AVAILABLE, "pyusb not installed in this interpreter")
    def test_read_packet_swallows_pyusb_timeout(self):
        class TimeoutIn:
            def read(self, size, timeout=None):
                raise fb.usb.core.USBTimeoutError("timeout")

        proto = fb.FastbootProtocol(FakeOut(), TimeoutIn())
        self.assertEqual(proto.read_packet(16), b"")

    def test_fastboot_protocol_rejects_none_endpoints(self):
        with self.assertRaises(ValueError):
            fb.FastbootProtocol(None, FakeIn())
        with self.assertRaises(ValueError):
            fb.FastbootProtocol(FakeOut(), None)


class TestOverflowFake(unittest.TestCase):
    def test_overflow_fill_sequence(self):
        pc = "getvar:max-download-size"
        size = 0x100010
        proto, out, _ = make_proto([b"OKAY", b"OKAY"])
        with redirect_stdout(io.StringIO()):
            tag, payload = proto.overflow(size=size, cmd=pc, fill=0x41, chunk=0x10000)
        self.assertEqual((tag, payload), (b"OKAY", b""))

        # write 0 = arm command, then the overflow chunks
        self.assertEqual(out.writes[0], pc.encode("ascii"))
        chunks = out.writes[1:]
        self.assertEqual([len(c) for c in chunks], fb.chunk_plan(size, 0x10000))
        self.assertTrue(all(len(c) % fb.MPS == 0 for c in chunks[:-1]))
        self.assertEqual(len(chunks[-1]), 0x10)  # short final packet

        sent = b"".join(chunks)
        expected = fb.build_overflow_buffer(cmd=pc, size=size, fill=0x41)
        self.assertEqual(sent, expected)
        self.assertEqual(sent[:len(pc)], pc.encode("ascii"))
        self.assertEqual(sent[len(pc):], b"\x41" * (size - len(pc)))

    def test_overflow_no_arm_first(self):
        proto, out, _ = make_proto([b"OKAY"])
        proto.overflow(size=0x100010, cmd=b"getvar:all", chunk=0x10000, arm_first=False)
        self.assertEqual(out.writes[0], fb.build_overflow_buffer(
            cmd=b"getvar:all", size=0x100010)[:0x10000])
        self.assertEqual(sum(len(w) for w in out.writes), 0x100010)
        self.assertEqual(out.writes[-1], b"A" * 0x10)

    def test_overflow_payload_and_patches(self):
        payload = bytes([0x55]) * 0x100010
        patches = [(0x100000, b"\xde\xad\xbe\xef"), (4, b"ZZ")]
        proto, out, _ = make_proto([b"OKAY"])
        proto.overflow(payload=payload, patches=patches, chunk=0x20000, arm_first=False)
        sent = b"".join(out.writes)
        expected = bytearray(payload)
        fb.apply_patches(expected, patches)
        self.assertEqual(sent, bytes(expected))
        self.assertEqual([len(w) for w in out.writes], fb.chunk_plan(0x100010, 0x20000))

    def test_overflow_size_derived_from_payload(self):
        payload = bytes([0x00]) * 0x100003
        proto, out, _ = make_proto([b"OKAY"])
        proto.overflow(payload=payload, chunk=0x10000, arm_first=False)
        self.assertEqual(sum(len(w) for w in out.writes), 0x100003)
        self.assertEqual(len(out.writes[-1]), 0x100003 % 0x10000)

    def test_overflow_guard_rails_refuse_before_any_write(self):
        proto, out, _ = make_proto([])
        with self.assertRaises(ValueError):
            proto.overflow(size=0x100200, cmd=b"getvar:all")  # multiple of MPS
        with self.assertRaises(ValueError):
            proto.overflow(size=0x100000, cmd=b"getvar:all")  # not past RX
        with self.assertRaises(ValueError):
            proto.overflow(cmd=b"getvar:all", payload=b"\x00" * 0x100010)
        self.assertEqual(out.writes, [])

    def test_overflow_requires_short_final_packet(self):
        proto, out, _ = make_proto([b"OKAY"])
        with self.assertRaises(ValueError):
            proto.overflow(size=0x100200, cmd=b"getvar:all")
        self.assertEqual(out.writes, [])

    def test_overflow_short_write_raises(self):
        # make only the chunk writes short (the arm command needs a full write)
        class ShortChunkOut(FakeOut):
            def write(self, data, timeout=None):
                data = bytes(data)
                self.writes.append(data)
                return len(data) if data.startswith(b"getvar:") else len(data) - 1

        proto = fb.FastbootProtocol(ShortChunkOut(), FakeIn([b"OKAY"]))
        with redirect_stdout(io.StringIO()):
            with self.assertRaises(IOError):
                proto.overflow(size=0x100010, cmd=b"getvar:all", chunk=0x10000, arm_first=True)


class TestDumpFake(unittest.TestCase):
    def test_dump_upload_data_two_streams_and_raw_log(self):
        hdr1 = b"UPLOAD_DATA_00008005_bl_log.bin".ljust(64, b"\0")
        body1 = (bytes(i & 0xFF for i in range(0x8000))
                 + bytes(i & 0xFF for i in range(0x8000)))
        # declared 0x8005 bytes -> 2 device chunks of 0x8000; only first 0x8005 kept
        hdr2 = b"UPLOAD_DATA_0000000a_kern_log.bin".ljust(64, b"\0")
        chunk2 = b"K" * 0x8000
        packets = [hdr1, body1[:0x8000], body1[0x8000:], hdr2, chunk2, b"OKAY"]

        with tempfile.TemporaryDirectory() as td:
            td_path = Path(td)
            log_path = td_path / "trace.log"
            proto, out, _ = make_proto(packets)
            results = proto.dump(out_dir=td_path, raw_log=log_path, chunk_size=0x8000)

            self.assertEqual(out.writes, [b"oem get_bk_log"])
            self.assertEqual([r["name"] for r in results], ["bl_log.bin", "kern_log.bin"])
            self.assertEqual([r["declared_size"] for r in results], [0x8005, 10])
            self.assertEqual([r["written"] for r in results], [0x8005, 10])
            self.assertEqual([r["framing"] for r in results], ["UPLOAD_DATA", "UPLOAD_DATA"])
            self.assertEqual((td_path / "bl_log.bin").read_bytes(), body1[:0x8005])
            self.assertEqual((td_path / "kern_log.bin").read_bytes(), b"K" * 10)

            log = log_path.read_text(encoding="utf-8")
            self.assertIn("raw fastboot packet log", log)
            self.assertIn("OUT len=14", log)  # "oem get_bk_log"
            self.assertIn("UPLOAD_DATA_00008005_bl_log.bin", log)
            self.assertIn("len=32768", log)
            self.assertEqual(log.count("\n"), 1 + 1 + 6)  # banner + OUT + 6 IN packets

    def test_dump_upload_data_out_file(self):
        hdr = b"UPLOAD_DATA_00000005_one.bin".ljust(64, b"\0")
        packets = [hdr, b"hello" + b"\x00" * (0x8000 - 5), b"OKAY"]
        with tempfile.TemporaryDirectory() as td:
            out_path = Path(td) / "single.bin"
            proto, _, _ = make_proto(packets)
            results = proto.dump(out_file=out_path, chunk_size=0x8000)
            self.assertEqual(out_path.read_bytes(), b"hello")
            self.assertEqual(len(results), 1)
            self.assertEqual(results[0]["path"], str(out_path))
            self.assertEqual(results[0]["written"], 5)

    def test_dump_data_tag_framing(self):
        body = bytes(range(256)) * 0x91  # 0x9100 bytes = 0x8000 + 0x1100
        hdr = b"DATA" + b"%08x" % len(body)
        packets = [hdr, body[:0x8000], body[0x8000:], b"OKAY"]
        with tempfile.TemporaryDirectory() as td:
            td_path = Path(td)
            proto, out, _ = make_proto(packets)
            results = proto.dump(cmd="oem get_bk_log", out_dir=td_path, chunk_size=0x8000)
            self.assertEqual(out.writes, [b"oem get_bk_log"])
            self.assertEqual(len(results), 1)
            self.assertEqual(results[0]["framing"], "DATA")
            self.assertEqual(results[0]["name"], "dump.bin")
            self.assertEqual((td_path / "dump.bin").read_bytes(), body)
            self.assertEqual(results[0]["written"], len(body))

    def test_dump_info_before_header_and_empty_okay_message(self):
        hdr = b"UPLOAD_DATA_00000002_x.bin".ljust(64, b"\0")
        packets = [b"INFOstarting\0", hdr, b"xy" + b"\x00" * (0x8000 - 2), b"OKAYdone\0"]
        with tempfile.TemporaryDirectory() as td:
            proto, _, _ = make_proto(packets)
            buf = io.StringIO()
            with redirect_stdout(buf):
                results = proto.dump(out_dir=td, chunk_size=0x8000)
            self.assertEqual(len(results), 1)
            self.assertIn("(bootloader) starting", buf.getvalue())
            self.assertIn("(bootloader) done", buf.getvalue())

    def test_dump_fail_raises(self):
        proto, _, _ = make_proto([b"FAILmagic not match.\0"])
        with tempfile.TemporaryDirectory() as td:
            with self.assertRaises(IOError) as cm:
                proto.dump(out_dir=td)
            self.assertIn("magic not match", str(cm.exception))

    def test_dump_unexpected_packet_raises(self):
        proto, _, _ = make_proto([b"WXYZwhatever"])
        with tempfile.TemporaryDirectory() as td:
            with self.assertRaises(IOError):
                proto.dump(out_dir=td)

    def test_dump_timeout_raises(self):
        proto, _, _ = make_proto([])
        with tempfile.TemporaryDirectory() as td:
            with self.assertRaises(IOError):
                proto.dump(out_dir=td)

    def test_dump_max_bytes_cap(self):
        hdr = b"UPLOAD_DATA_00000100_big.bin".ljust(64, b"\0")
        proto, _, _ = make_proto([hdr])
        with tempfile.TemporaryDirectory() as td:
            with self.assertRaises(IOError):
                proto.dump(out_dir=td, max_bytes=0x80)
            self.assertFalse((Path(td) / "big.bin").exists())

    def test_dump_short_non_final_chunk_raises(self):
        hdr = b"UPLOAD_DATA_00010001_big.bin".ljust(64, b"\0")
        # 0x10001 needs 3 chunks of 0x8000; give only 0x100 bytes for the first
        proto, _, _ = make_proto([hdr, b"A" * 0x100, b"B" * 0x8000, b"C" * 0x8000, b"OKAY"])
        with tempfile.TemporaryDirectory() as td:
            with self.assertRaises(IOError):
                proto.dump(out_dir=td, chunk_size=0x8000)

    def test_packet_logger_alone(self):
        with tempfile.TemporaryDirectory() as td:
            p = Path(td) / "log.txt"
            with fb.PacketLogger(p, preview_bytes=8) as lg:
                lg.log("OUT", b"getvar:all")
                lg.log("IN", bytes(range(20)))
            text = p.read_text(encoding="utf-8")
            self.assertIn("OUT len=10", text)
            self.assertIn("IN  len=20", text)
            self.assertIn("ascii=|getvar:a|", text)
            self.assertIn("(+12 B)", text)


# --------------------------------------------------------------------------
# build_overflow_payload.py
# --------------------------------------------------------------------------
class TestBuildOverflowPayload(unittest.TestCase):
    def test_build_from_spec_dict(self):
        spec = {
            "size": "0x100010",
            "cmd": "getvar:max-download-size",
            "fill": "0x00",
            "patches": [
                {"offset": "0x100000", "hex": "deadbeef"},
                {"offset": "0x10", "hex": " 4142 43 "},
                "0x100004:00",
            ],
        }
        buf, summary = bop.build_payload_from_spec(spec, Path("."))
        self.assertEqual(len(buf), 0x100010)
        # patch at 0x10 lands inside the 24-byte command ("getvar:max-download-size")
        cmd = b"getvar:max-download-size"
        self.assertEqual(buf[:0x10], cmd[:0x10])
        self.assertEqual(buf[0x10:0x13], b"ABC")
        self.assertEqual(buf[0x13:24], cmd[0x13:])
        self.assertEqual(buf[24], 0)  # fill 0x00 after the command
        self.assertEqual(buf[0x100000:0x100005], b"\xde\xad\xbe\xef\x00")
        self.assertEqual(summary["size"], 0x100010)
        self.assertEqual(summary["fill"], 0)
        self.assertEqual(len(summary["patches"]), 3)
        fb.validate_overflow_transfer(len(buf))

    def test_build_from_cli_only_flags(self):
        with tempfile.TemporaryDirectory() as td:
            out = Path(td) / "payload.bin"
            buf = io.StringIO()
            with redirect_stdout(buf):
                bop.main(["-o", str(out), "--size", "0x100010", "--cmd", "getvar:all",
                          "--fill", "0", "--patch", "0x100000:deadbeef"])
            raw = out.read_bytes()
            self.assertEqual(len(raw), 0x100010)
            self.assertEqual(raw[:10], b"getvar:all")
            self.assertEqual(raw[10:13], b"\x00\x00\x00")
            self.assertEqual(raw[0x100000:0x100004], b"\xde\xad\xbe\xef")
            self.assertIn("wrote", buf.getvalue())
            self.assertIn("sha256=", buf.getvalue())

    def test_text_spec_file(self):
        with tempfile.TemporaryDirectory() as td:
            td_path = Path(td)
            spec_path = td_path / "spec.txt"
            spec_path.write_text(
                "# test spec\n"
                "size=0x100010\n"
                "cmd=getvar:max-download-size\n"
                "fill=0x41\n"
                "patch=0x100000:deadbeef\n"
                "patch=0x100004:00\n",
                encoding="utf-8")
            spec = bop.load_spec_file(spec_path)
            self.assertEqual(spec["size"], "0x100010")
            self.assertEqual(spec["cmd"], "getvar:max-download-size")
            self.assertEqual(spec["patches"], ["0x100000:deadbeef", "0x100004:00"])
            buf, summary = bop.build_payload_from_spec(spec, td_path)
            self.assertEqual(len(buf), 0x100010)
            self.assertEqual(buf[:24], b"getvar:max-download-size")
            self.assertEqual(buf[24], 0x41)
            self.assertEqual(buf[0x100000:0x100005], b"\xde\xad\xbe\xef\x00")
            self.assertEqual(len(summary["patches"]), 2)

    def test_json_spec_file_with_file_and_byte_patches(self):
        with tempfile.TemporaryDirectory() as td:
            td_path = Path(td)
            (td_path / "tail.bin").write_bytes(b"TAILBYTES")
            spec_path = td_path / "spec.json"
            spec_obj = {
                "size": 0x100011,
                "cmd_hex": b"getvar:all".hex(),
                "fill": 0x41,
                "patches": [
                    {"offset": 0x100000, "file": "tail.bin"},
                    {"offset": 0x40, "byte": "0x00", "length": 16},
                ],
            }
            spec_path.write_text(json.dumps(spec_obj), encoding="utf-8")
            spec = bop.load_spec_file(spec_path)
            buf, summary = bop.build_payload_from_spec(spec, td_path)
            self.assertEqual(len(buf), 0x100011)
            self.assertEqual(buf[:10], b"getvar:all")
            self.assertEqual(buf[0x40:0x50], b"\x00" * 16)
            self.assertEqual(buf[0x100000:0x100009], b"TAILBYTES")
            self.assertEqual(summary["cmd"], b"getvar:all")

    def test_build_from_spec_file_via_main_and_cli_override(self):
        with tempfile.TemporaryDirectory() as td:
            td_path = Path(td)
            spec_path = td_path / "spec.json"
            out1 = td_path / "p1.bin"
            out2 = td_path / "p2.bin"
            spec_path.write_text(json.dumps({
                "size": "0x100010",
                "cmd": "getvar:max-download-size",
                "fill": "0x00",
                "patches": [{"offset": "0x100000", "hex": "01"}],
            }), encoding="utf-8")
            with redirect_stdout(io.StringIO()):
                bop.main([str(spec_path), "-o", str(out1)])
                bop.main([str(spec_path), "-o", str(out2), "--fill", "0x42",
                          "--patch", "0x10:aabb"])
            raw1 = out1.read_bytes()
            self.assertEqual(len(raw1), 0x100010)
            self.assertEqual(raw1[0x100000], 1)
            raw2 = out2.read_bytes()
            self.assertEqual(raw2[24], 0x42)
            self.assertEqual(raw2[0x10:0x12], b"\xaa\xbb")
            self.assertEqual(raw2[0x100000], 1)  # spec patch still applied

    def test_builder_errors(self):
        base = {"size": "0x100010", "cmd": "getvar:all"}
        cases = [
            {**base, "size": "0x100000"},                    # too small
            {**base, "size": "0x100200"},                    # multiple of MPS
            {**base, "size": "0x1000001"},                   # too big
            {**base, "cmd": "split", "cmd_hex": "00"},       # both cmd forms
            {**base, "cmd": "x" * 65},                       # cmd > 64-byte window
            {**base, "patches": [{"offset": "0x100010", "hex": "00"}]},  # out of range
            {**base, "patches": [{"offset": "0x10"}]},       # no data
            {**base, "patches": [{"hex": "00"}]},            # no offset
            {"cmd": "getvar:all"},                           # missing size
        ]
        for spec in cases:
            with self.assertRaises(ValueError, msg=repr(spec)):
                bop.build_payload_from_spec(spec, Path("."))

    def test_builder_fill_only_without_cmd(self):
        buf, summary = bop.build_payload_from_spec(
            {"size": "0x100010", "fill": "0x00", "patches": ["0x100000:01"]}, Path("."))
        self.assertEqual(len(buf), 0x100010)
        self.assertEqual(buf[0x100000], 1)
        self.assertEqual(buf[:0x100000], b"\x00" * 0x100000)
        self.assertEqual(summary["cmd"], b"")

    def test_load_spec_rejects_unknown_keys(self):
        with tempfile.TemporaryDirectory() as td:
            p = Path(td) / "bad.txt"
            p.write_text("size=0x100010\nbogus=1\n", encoding="utf-8")
            with self.assertRaises(ValueError):
                bop.load_spec_file(p)

    def test_parse_int_and_clean_hex(self):
        self.assertEqual(bop.parse_int("0x10"), 16)
        self.assertEqual(bop.parse_int(42), 42)
        self.assertEqual(bop.parse_int("42"), 42)
        with self.assertRaises(ValueError):
            bop.parse_int(True)
        with self.assertRaises(ValueError):
            bop.parse_int("nope")
        self.assertEqual(bop.clean_hex("0xDE AD"), "DEAD")
        with self.assertRaises(ValueError):
            bop.clean_hex("0x")


if __name__ == "__main__":
    unittest.main()
