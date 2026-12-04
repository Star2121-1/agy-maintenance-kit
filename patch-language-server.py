import hashlib
import mmap
import os
import re
import shutil
import sys

SIG = re.compile(rb"\x80\x78\x08\x00\x74.\x48\x8b.\x24.\x48\x89.\x60", re.S)
PATCHED = re.compile(rb"\xc6\x40\x08\x01\x90\x90\x48\x8b.\x24.\x48\x89.\x60", re.S)
FIX = b"\xc6\x40\x08\x01\x90\x90"


def main():
    if len(sys.argv) != 3:
        print("usage: patch-language-server.py <language_server.exe> <backup.exe>")
        return 2

    path, backup = sys.argv[1], sys.argv[2]
    if os.path.abspath(path) == os.path.abspath(backup):
        print("backup path must differ from target file")
        return 6

    with open(path, "rb") as f:
        mm = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
        unpatched = [m.start() for m in SIG.finditer(mm)]
        patched = [m.start() for m in PATCHED.finditer(mm)]
        mm.close()

    print(f"file: {path}")
    print(f"size: {os.path.getsize(path)}")
    print(f"unpatched hits: {len(unpatched)} {[hex(x) for x in unpatched]}")
    print(f"patched hits:   {len(patched)} {[hex(x) for x in patched]}")

    if len(patched) == 1 and len(unpatched) == 0:
        print("already patched")
        return 0

    if len(unpatched) != 1:
        print("signature count is not 1; refusing to patch")
        return 3

    if not os.path.exists(backup):
        backup_dir = os.path.dirname(backup)
        if backup_dir:
            os.makedirs(backup_dir, exist_ok=True)
        shutil.copy2(path, backup)
        print(f"backup created: {backup}")

    if os.path.getsize(backup) != os.path.getsize(path):
        print("backup size does not match current file; refusing to patch")
        return 6

    with open(path, "rb") as f:
        before = hashlib.sha256(f.read()).hexdigest()
    with open(backup, "rb") as f:
        backup_hash = hashlib.sha256(f.read()).hexdigest()
    if backup_hash != before:
        print("backup hash does not match current file; refusing to patch")
        return 6

    offset = unpatched[0]
    with open(path, "r+b") as f:
        f.seek(offset)
        old = f.read(6)
        if old[:5] != b"\x80\x78\x08\x00\x74":
            print(f"unexpected bytes at {hex(offset)}: {old.hex()}")
            return 4
        f.seek(offset)
        f.write(FIX)
        f.flush()
        os.fsync(f.fileno())

    with open(path, "rb") as f:
        after = hashlib.sha256(f.read()).hexdigest()

    print(f"patched at: {hex(offset)}")
    print(f"sha256 before: {before}")
    print(f"sha256 after:  {after}")

    with open(path, "rb") as f:
        mm = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
        ok_patched = len([m.start() for m in PATCHED.finditer(mm)])
        ok_unpatched = len([m.start() for m in SIG.finditer(mm)])
        mm.close()

    print(f"verify patched:   {ok_patched}")
    print(f"verify unpatched: {ok_unpatched}")
    if ok_patched == 1 and ok_unpatched == 0:
        return 0

    print(f"verification failed; restoring backup: {backup}")
    shutil.copy2(backup, path)
    return 5


if __name__ == "__main__":
    raise SystemExit(main())
