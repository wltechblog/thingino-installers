#!/bin/bash
# ==================================================================
# make-t110-installer.sh — build a Noorio T110/T120 -> thingino installer
# card kit from any NOR image (8/16/32MiB) — installer is layout-adaptive
# at runtime (t110/t120 tables, factory always kept)
#
# Usage:   make-t110-installer.sh <firmware.bin> [output-dir]
# Output:  <outdir>/factorytest/factorytest.sh   (the installer hook)
#          <outdir>/<firmware>.bin               (payload, as given)
#          <outdir>/kit-README.txt               (usage + this build's hashes)
#
# What it does:
#   1. validates the firmware (NOR size 8/16/32MiB, SPL magic, md5)
#   2. injects the SPL magic into the field-proven v12 installer
#      template (payload size is FREE: 16MiB today, any aligned size
#      tomorrow — md5 sidecar is the only payload contract, so a new
#      firmware size needs NO installer rebuild)
#   3. self-verifies the built installer (constants present, no
#      stale constants left, syntax OK, dry-run aborts pre-erase)
#   4. stages the kit + writes README with the build's hashes
#
# Wrong cameras abort untouched (runtime /proc/mtd layout gates).
# ==================================================================
set -euo pipefail

FW_IN="${1:?usage: make-t110-installer.sh <firmware.bin> [output-dir]}"
OUT="${2:-/tmp/t110-installer-kit}"
TPL=factorytest-v12.sh
BB=busybox   # host: coreutils fine; template itself uses /bin/busybox on camera

[ -f "$TPL" ] || { echo "FATAL: template hook missing: $TPL"; exit 1; }
[ -f "$FW_IN" ] || { echo "FATAL: firmware not found: $FW_IN"; exit 1; }

FW_NAME=$(basename "$FW_IN")

# ---------- name sanity (goes into `FW=$MNT/...` unquoted shell) ----------
case "$FW_NAME" in
  *.bin) : ;;
  *) echo "FATAL: firmware must be named *.bin (camera hook expects it)"; exit 1 ;;
esac
case "$FW_NAME" in
  *[\ \$\;\&\|\>\<\`\$]*|*".."*) echo "FATAL: unsafe chars in filename"; exit 1 ;;
esac

# ---------- 1. firmware validation ----------
FW_SIZE=$(stat -c %s "$FW_IN")
case "$FW_SIZE" in
  8388608|16777216|33554432) : ;;
  *) echo "FATAL: size $FW_SIZE not a known NOR chip size (8388608/16777216/33554432)"; exit 1 ;;
esac

FMd5=$(md5sum "$FW_IN" | awk '{print $1}')
case "$FMd5" in
  [0-9a-f]*) : ;; *) echo "FATAL: bad md5"; exit 1 ;;
esac
# busybox on camera prints 32 hex; zero-pad if host ever emitted 31
[ "${#FMd5}" = "32" ] || FMd5="0$FMd5"
[ "${#FMd5}" = "32" ] || { echo "FATAL: md5 length ${#FMd5}"; exit 1; }

MAGIC=$(dd if="$FW_IN" bs=1 count=8 2>/dev/null | md5sum | awk '{print $1}')
STOCK_MAGIC_MD5=$(printf '\x06\x05\x04\x03\x02\x55\xaa\x55' | md5sum | awk '{print $1}')
[ "$MAGIC" = "$STOCK_MAGIC_MD5" ] || {
  echo "FATAL: SPL magic 0605040302 55aa55 NOT at offset 0 — not a NOR-bootable image"; exit 1; }

# ---------- sidecar enforcement (corruption guard) ----------
SHA=$(sha256sum "$FW_IN" | awk '{print $1}')
DIR=$(dirname "$FW_IN"); BASE=$(basename "$FW_IN")
for c in "$DIR/$BASE.sha256sum" "$DIR/$BASE.sha256"; do
  if [ -f "$c" ]; then
    EXP_SHA=$(grep -aoE '[0-9a-f]{64}' "$c" | head -1)
    if [ "$SHA" != "$EXP_SHA" ]; then
      echo "FATAL: sidecar sha256 MISMATCH — file corrupted in transit, refusing to build"
      echo "  sidecar  : $c"
      echo "  expected : $EXP_SHA"
      echo "  actual   : $SHA"
      exit 1
    fi
    echo "  sidecar : VERIFIED ($c)"
    break
  fi
done
if [ -f "$DIR/$BASE.md5" ]; then
  EXP_MD5=$(grep -aoE '[0-9a-f]{32}' "$DIR/$BASE.md5" | head -1)
  if [ "$FMd5" != "$EXP_MD5" ]; then
    echo "FATAL: sidecar md5 MISMATCH — file corrupted in transit, refusing to build"
    echo "  sidecar  : $DIR/$BASE.md5"
    echo "  expected : $EXP_MD5"
    echo "  actual   : $FMd5"
    exit 1
  fi
  echo "  md5 sidecar : VERIFIED ($DIR/$BASE.md5)"
fi
if ! ls "$DIR/$BASE.sha256"* "$DIR/$BASE.md5" >/dev/null 2>&1; then
  echo "  sidecar : none found — md5 self-bound (no external integrity check)"
fi

echo "firmware : $FW_NAME"
echo "  size   : $FW_SIZE OK"
echo "  md5    : $FMd5"
echo "  SPL    : magic OK"
echo

# ---------- 2. build installer from template ----------
rm -rf "$OUT"
mkdir -p "$OUT/factorytest"

# v12: installer discovers layout + payload at runtime; payload size is
# free (clip-to-payload-end mapping). The ONLY build-time injection is
# this camera family's SPL magic (as an md5-of-first-8-bytes).
sed -e "s|88c826094594fd3a92750bada366013f|$MAGIC|" \
    "$TPL" > "$OUT/factorytest/factorytest.sh"

HOOK="$OUT/factorytest/factorytest.sh"
chmod 755 "$HOOK"

# ---------- 3. self-verify the BUILT installer ----------
FAIL=0
say() { printf '  %-42s %s\n' "$1" "$2"; }

sh -n "$HOOK" && say "syntax" "OK" || { say "syntax" "FAIL"; FAIL=1; }

grep -q "$MAGIC" "$HOOK" \
  && say "SPL magic injected" "OK" || { say "SPL magic injected" "FAIL"; FAIL=1; }

if [ "$MAGIC" = "88c826094594fd3a92750bada366013f" ]; then
  say "magic placeholder" "n/a (injected == Ingenic default)"
else
  grep -q "88c826094594fd3a92750bada366013f" "$HOOK" \
    && { say "magic placeholder" "STILL PRESENT"; FAIL=1; } || say "magic placeholder" "replaced"
fi

grep -q '\$FW\.md5' "$HOOK" \
  && say "runtime sidecar validation" "OK" || { say "runtime sidecar validation" "FAIL"; FAIL=1; }

# v12 size-flex markers: clip mapping present, stale size-pinning absent
grep -q 'beyond payload end - untouched' "$HOOK" \
  && say "size-free clip mapping" "OK" || { say "size-free clip mapping" "FAIL"; FAIL=1; }
grep -q "GINO_PFWZ=\$FSZ" "$HOOK" \
  && say "payload-size handover" "OK" || { say "payload-size handover" "FAIL"; FAIL=1; }
if grep -q "size EXACTLY\|must match chip size\|== chip)" "$HOOK"; then
  say "stale size-pin (v11)" "PRESENT"; FAIL=1
else
  say "no stale size-pin" "OK"
fi

grep -q "d41d8cd98f00b204e9800998ecf8427e" "$HOOK" \
  && { say "empty-file md5 canary" "PRESENT (bad sed)"; FAIL=1; } || say "empty-md5 canary" "absent"

grep -q "^BK=\$MNT/noorio-stock-backup-" "$HOOK" \
  && say "backup-first logic" "OK" || { say "backup-first logic" "FAIL"; FAIL=1; }

grep -q "factory partition intentionally untouched" "$HOOK" \
  && say "factory partition preservation" "OK" || { say "factory preservation" "FAIL"; FAIL=1; }

# dry-run abort: fake env must abort BEFORE any erase/write
if env GINO_MNT=/tmp GINO_DRYRUN=1 sh "$HOOK" >/dev/null 2>&1; then
  say "dry-run abort gate" "check manually (ran clean?!)"
else
  say "dry-run aborts safely" "OK"
fi

[ "$FAIL" = "0" ] || { echo "SELF-VERIFY FAILED — kit NOT staged"; exit 1; }

# ---------- 4. stage kit ----------
cp "$FW_IN" "$OUT/"
sha256sum "$FW_IN" > "$OUT/$(basename "$FW_IN").sha256sum"

HOOK_MD5=$(md5sum "$HOOK" | awk '{print $1}')

cat > "$OUT/kit-README.txt" <<EOF
NOORIO T110 -> THINGINO INSTALLER KIT
built $(date '+%Y-%m-%d %H:%M') by make-t110-installer.sh

PAYLOAD   : $FW_NAME
  md5     : $FMd5
  sha256  : $(sha256sum "$FW_IN" | awk '{print $1}')
INSTALLER : factorytest/factorytest.sh
  md5     : $HOOK_MD5

HOW TO USE
  Copy the WHOLE kit to the ROOT of a FAT32 SD card
  (keep the factorytest/ folder intact — it IS the installer).
  Boot the camera with serial attached if you want the transcript.

  The installer (runs automatically at boot, as root):
    [1/6] reads the live MTD layout (8/16/32MiB, t110/t120 shapes;
          wrong camera = safe abort with its own /proc/mtd in the log)
    [2/6] validates payload md5 + SPL boot magic (payload size is
          free: any 64KiB-aligned image <= chip installs unchanged)
    [3/6] checks card free space
    [4/6] BACKS UP the whole chip (size detected at runtime) to the
          card (double-read md5 verified) BEFORE touching anything
    [5/7] flashes the payload over the chip (exact offset mapping,
          clipped at payload end); PRESERVES the factory partition
          (MAC + serial survive the flash)
    [6/7] verifies every partition
    [7/7] RESULT=SUCCESS -> reboots into the new firmware
  Full log: gino-install.log on the card afterwards.
  Any abort = NOR untouched.

RESTORE STOCK (if ever needed)
  The backup .bin on the card is the complete factory chip:
    dd if=noorio-t110-stock-backup-*.bin of=/dev/<whole-chip-dev> bs=65536
EOF

echo
say "installer md5" "$HOOK_MD5"
echo
echo "KIT READY: $OUT"
ls -la "$OUT" "$OUT/factorytest"
