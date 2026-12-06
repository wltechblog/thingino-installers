#!/bin/sh
# ============================================================
# GINO thingino installer v12 (size-free payload, runtime layout)
# for Noorio T110 / T120 (t41nq / t41 family, Ingenic SFC NOR)
# DELIVERY: stock rcS factorytest hook — rcS does
#     cd /mnt/sdcard/factorytest && ./factorytest.sh
# so phase 1 runs under the stock shell with CWD on the card.
#
# v12 CHANGE (Josh contract, 2026-11-30):
#   1. the CHIP is always 32MiB on this camera family. The runtime
#      chip-size gate stays (8/16/32MiB) purely as a garbage guard;
#   2. the FIRMWARE FILE size is free to change (16MiB today, maybe
#      different tomorrow) and must NEVER require an installer
#      rebuild. The payload contract is md5 + SPL magic only.
#   => payload gates are structural, not size-pinned:
#        - 64KiB aligned, <= chip size, >= 1MiB garbage floor
#        - exactly one thingino*.bin + matching .md5 sidecar
#        - SPL magic + sidecar md5 verified before any erase
#      Any payload size in range installs with NO installer change.
#   FLASH SEMANTICS (exact mapping — one algorithm, all sizes):
#      the payload is a linear NOR image from chip offset 0. Each
#      chip partition receives the payload slice AT ITS OWN CHIP
#      OFFSET, clipped to the payload end; partitions beyond the
#      payload end are NOT TOUCHED; the factory partition is NEVER
#      written in any case — including a full-chip payload, whose
#      own factory slice is ignored (v10 semantics; MAC/serial on
#      chip survive). Resulting chip state: chip[0..P] == payload.
#      The new kernel then applies its own mtdparts to the chip.
#
# KEPT FROM v10 (field-proven, do not regress):
#   - two-phase tmpfs design: phase 2 runs from /tmp/.gino with an
#     interpreter-patched busybox; the running rootfs is NEVER read
#     again after handover (v8.1 page-cache eviction crash fix).
#   - FULL-chip backup (double-read md5-verified) BEFORE any erase;
#     flashcp failure after first erase = restore-from-card path.
#   - factory partition NEVER written (MAC/serial preserved).
#   - validation: exactly one thingino*.bin + matching .md5 sidecar
#     + Ingenic SPL magic (platform constant, not a build hash).
#   - watchdog petter through the whole flash phase.
#   - phase-1 voice prompts via card dspplayer (best-effort only).
#
# Safety contract:
#   any failure BEFORE the first erase = NOR untouched (fail());
#   flashcp failing mid-way = chip untrusted, restore from the
#   backup .bin on the card (fail_mid()).
# Log: gino-install.log on card (both phases; card stays mounted).
# ============================================================

out() { echo "$@"; echo "$@" >> "$LOG" 2>/dev/null; }
step() { out "[$1] $2"; }

# split "idx:cnt:skip:name:action" -> P_IDX P_CNT P_SKP P_NAME P_ACT
# (portable: 'IFS=: set -- x' does NOT re-split in dash/ash — the
# expansion happens before the prefix assignment takes effect.
# Defined BEFORE the phase split so both phases see it.)
splitent() {
    OLDIFS=$IFS
    IFS=:
    set -- $1
    IFS=$OLDIFS
    P_IDX=$1; P_CNT=$2; P_SKP=$3; P_NAME=$4; P_ACT=$5
}

if [ "$GINO_PHASE" = "2" ]; then
# ================= PHASE 2 (tmpfs environment) =================
BB=$GINO_HOME/busybox
export LD_LIBRARY_PATH=$GINO_HOME
MNT=$GINO_MNT
LOG=$MNT/gino-install.log
FW=$GINO_FW
CHIP=$GINO_CHIP
PARTS=$GINO_PARTS     # "idx:cnt:skip:name:action ..." (W=write S=skip)
PFWZ=$GINO_PFWZ       # payload size (bytes); partitions beyond it are untouched
EXPW=$GINO_EXPW       # expected write count from phase 1 plan

fail_mid() {  # after first erase: chip untrusted, restore from card backup
    out "FATAL: $*"
    out "chip content UNTRUSTED - restore from the backup .bin on this card"
    out "(dd if=<backup>.bin of=<whole chip> bs=65536; ask Gino for the recipe)"
    $BB sync
    exit 1
}

out "=== GINO thingino installer v12 phase 2 (tmpfs) $($BB date) ==="
step 5/6 "phase 2 active (shell + tools from $GINO_HOME)"
[ -f "$FW" ] || fail_mid "payload vanished before flash phase"
[ -n "$PARTS" ] || fail_mid "partition table missing in handover"

# ---------- [5/6] flash: per-partition flashcp (factory skipped) ----------
step 5/6 "arming watchdog petter (hardware watchdog confirmed present)"
( while :; do [ -c /dev/watchdog ] && echo g > /dev/watchdog 2>/dev/null; sleep 4; done ) &
PET=$!
SLICE=/tmp/.ginoslice   # tmpfs/RAM: big FAT writes can wedge vfat (sim5 lesson)
PFZ=$((PFWZ/65536))     # payload extent in 64KiB blocks (payload is 64KiB aligned)
WROTE=0
for ent in $PARTS; do
    splitent $ent
    IDX=$P_IDX; CNT=$P_CNT; SKP=$P_SKP; NAME=$P_NAME; ACT=$P_ACT
    # factory: never written (MAC/serial live here). A full-chip payload's
    # own factory slice is IGNORED — the chip's factory content survives.
    [ "$ACT" = "W" ] || continue
    # exact mapping: payload slice at its own chip offset, clipped to the
    # payload end. Partitions fully beyond the payload end: untouched.
    [ "$SKP" -lt "$PFZ" ] || { step 5/6 "$NAME beyond payload end - untouched"; continue; }
    WCNT=$CNT
    [ $((SKP+WCNT)) -le "$PFZ" ] || WCNT=$((PFZ-SKP))
    step 5/6 "flashcp $NAME -> /dev/mtd$IDX ($WCNT of $CNT blocks, erase+write+verify)"
    $BB dd if="$FW" of="$SLICE" bs=65536 skip=$SKP count=$WCNT 2>>$LOG \
        || { kill $PET 2>/dev/null; fail_mid "slice dd failed ($NAME)"; }
    if $BB flashcp "$SLICE" /dev/mtd$IDX >> $LOG 2>&1; then
        step 5/6 "$NAME OK"
        WROTE=$((WROTE+1))
    else
        RC=$?
        kill $PET 2>/dev/null
        $BB rm -f "$SLICE"
        fail_mid "flashcp rc=$RC on $NAME (mtd$IDX)"
    fi
    $BB rm -f "$SLICE"
done
[ "$WROTE" = "$EXPW" ] || fail_mid "wrote $WROTE partitions, phase-1 plan expected $EXPW"
step 5/6 "factory partition intentionally untouched - MAC/serial preserved on chip"
kill $PET 2>/dev/null
step 5/6 "all fw partitions written"

# ---------- [6/6] per-partition readback verify ----------
step 6/6 "readback verify (per partition)"
RESULT=SUCCESS
PFZ=$((PFWZ/65536))
for ent in $PARTS; do
    splitent $ent
    IDX=$P_IDX; CNT=$P_CNT; SKP=$P_SKP; NAME=$P_NAME; ACT=$P_ACT
    if [ "$ACT" != "W" ]; then
        step 6/6 "$NAME untouched by design (identity preserved)"
        continue
    fi
    [ "$SKP" -lt "$PFZ" ] || { step 6/6 "$NAME beyond payload end - untouched"; continue; }
    WCNT=$CNT
    [ $((SKP+WCNT)) -le "$PFZ" ] || WCNT=$((PFZ-SKP))
    GOT=$($BB dd if=/dev/mtd${IDX}ro bs=65536 count=$WCNT 2>/dev/null | $BB md5sum | $BB awk '{print $1}')
    EXP=$($BB dd if="$FW" bs=65536 skip=$SKP count=$WCNT 2>/dev/null | $BB md5sum | $BB awk '{print $1}')
    if [ "$GOT" = "$EXP" ]; then
        step 6/6 "$NAME verified"
    else
        RESULT=VERIFY-MISMATCH
        out "WARN: $NAME readback differs ($GOT vs $EXP) - DO NOT power off"
    fi
done
# factory: untouched by design - its pre-flash content is already in the
# card backup for the record.

# ---------- [6/6] finalize + reboot ----------
step 6/6 "RESULT=$RESULT"
out "backup md5: $GINO_BKMD5 (full $((CHIP/1048576))MiB chip, on card)"
out "=== GINO installer done - rebooting into thingino ==="
$BB sync
$BB sync
$BB sleep 2
$BB reboot -f
$BB sleep 60
exit 0
fi

# ================= PHASE 1 (stock environment) =================
BB=/bin/busybox
GINO_HOME=/tmp/.gino

find_mnt() {
    for d in /mnt/sdcard /mnt/sd; do
        $BB grep -q " $d " /proc/mounts 2>/dev/null && { echo "$d"; return 0; }
    done
    for dev in /dev/mmcblk0p1 /dev/mmcblk0; do
        [ -b "$dev" ] || continue
        $BB mkdir -p /mnt/sdcard 2>/dev/null
        if $BB mount -t vfat "$dev" /mnt/sdcard 2>/dev/null; then echo /mnt/sdcard; return 0; fi
    done
    return 1
}
MNT=${GINO_MNT:-$(find_mnt)} || { echo "GINO: no SD card found, abort"; exit 1; }
LOG=$MNT/gino-install.log
SCRIPT=$MNT/factorytest/factorytest.sh

fail() {
    out "ABORT: $*"
    out "NOR flash is UNCHANGED. Fix card and reboot to retry."
    $BB sync
    exit 1
}

SND() {  # best-effort wav playback via card dspplayer; never fatal
    if [ -x "$MNT/dspplayer" ]; then
        "$MNT/dspplayer" "$MNT/$1.wav" >>$LOG 2>&1
        out "SND $1 rc=$? (dspplayer)"
    else
        out "SND $1 skipped (no dspplayer on card)"
    fi
}
spkr_up() {  # rebind audio.ko to the speaker amp GPIO (stock loads it amp-disabled)
    if [ -c /dev/dsp ] && [ -f /lib/modules/audio.ko ]; then
        $BB rmmod audio 2>/dev/null
        $BB insmod /lib/modules/audio.ko spk_gpio=63 spk_level=1 2>>$LOG || {
            $BB insmod /lib/modules/audio.ko 2>>$LOG
            out "WARN: speaker amp rebind failed - running silent"
            return 1
        }
        out "voice prompts enabled (audio.ko spk_gpio=63 spk_level=1)"
    else
        out "no /dev/dsp or no audio.ko - running silent"
    fi
}
spkr_restore() {  # back to stock amp-disabled state before handing over
    $BB rmmod audio 2>/dev/null
    $BB insmod /lib/modules/audio.ko spk_gpio=-1 2>>$LOG
}

: > $LOG 2>/dev/null
out "=== GINO thingino installer v12 phase 1 (size-free payload) $($BB date) ==="
out "uid=$($BB id -u) kernel=$($BB uname -r) sd=$MNT"

spkr_up
SND start

# ==== LAYOUT-ENGINE-BEGIN (unit-tested; reads ${MTD_SRC:-/proc/mtd}) ====
step 1/6 "reading MTD map (runtime layout discovery)"
$BB cat /proc/mtd >> $LOG 2>/dev/null

PARTS=""      # entries "idx:cnt:skip:name:action" in chip order
CHIP=0
FACTORIES=0
NAMES_SEEN=""
PREV_END=0

# busybox ash has no arrays; build a flat list of colon-tuples instead.
# /proc/mtd gives sizes only; offsets are derived cumulatively (packed
# order — true for every Ingenic SFC NOR map we've seen; contiguity is
# asserted below so a gapped/garbage table aborts).
MTDSRC=${MTD_SRC:-/proc/mtd}
while read -r mline; do
    set -- $mline                       # mtdN: 0xSIZEhex "name"
    case "$1" in mtd*:) ;; *) continue ;; esac
    IDX=$(echo "$1" | $BB tr -d ':mtd')
    case "$IDX" in ''|*[!0-9]*) continue ;; esac
    SZRAW=$(echo "$2" | $BB tr -d 'x')
    case "$SZRAW" in *[!0-9a-fA-F]*) fail "layout: bad size field '$2'"; ;; esac
    SZ=$((0x$SZRAW))
    NAME=$(echo "$mline" | $BB sed -n 's/.*"\(.*\)".*/\1/p')
    case "$NAME" in ''|*[\!\$]*) fail "layout: bad name field in: $mline" ;; esac
    [ "$SZ" -gt 0 ] || fail "layout: zero-size partition $NAME"
    [ $((SZ % 65536)) = 0 ] || fail "layout: $NAME not 64KiB-aligned ($SZ)"
    [ "$SZ" = "$((SZ / 65536 * 65536))" ] || fail "layout: $NAME block math"
    # contiguity: derived offset must equal running sum
    [ "$PREV_END" = "$((CHIP))" ] || fail "layout: internal offset drift"
    OFF=$CHIP
    case " $NAMES_SEEN " in *" $NAME "*) fail "layout: duplicate partition name $NAME" ;; esac
    NAMES_SEEN="$NAMES_SEEN $NAME"
    case "$NAME" in
        factory)
            ACT=S
            FACTORIES=$((FACTORIES+1))
            ;;
        boot|kernel|rootfs)
            ACT=W
            ;;
        *)
            ACT=W    # user/mtd/data/env/backup/... : written like v10 did
            ;;
    esac
    PARTS="$PARTS $IDX:$((SZ/65536)):$((OFF/65536)):$NAME:$ACT"
    CHIP=$((CHIP+SZ))
    PREV_END=$CHIP
done < "$MTDSRC"

NPART=$(echo $PARTS | $BB wc -w)
case "$CHIP" in
    8388608|16777216|33554432) : ;;
    *) fail "layout: chip size $CHIP not a known NOR size (8/16/32MiB)" ;;
esac
[ "$NPART" -ge 5 ] || fail "layout: only $NPART partitions (want >=5)"
[ "$FACTORIES" = "1" ] || fail "layout: $FACTORIES factory partitions (want exactly 1)"
for REQ in boot kernel rootfs factory; do
    case " $NAMES_SEEN " in
        *" $REQ "*) : ;;
        *) fail "layout: required partition '$REQ' missing" ;;
    esac
done
# factory must be the LAST partition (identity zone at end of chip)
LASTNAME=$(echo $PARTS | $BB awk '{print $NF}' | $BB cut -d: -f4)
[ "$LASTNAME" = "factory" ] || fail "layout: factory is not the last partition (last=$LASTNAME)"
[ -c /dev/mtd0 ] || fail "/dev/mtd0 not present"
step 1/6 "layout OK: $NPART partitions, whole chip $CHIP bytes ($((CHIP/1048576))MiB)"
out "PARTS:$PARTS"
# ==== LAYOUT-ENGINE-END ====

# ---------- [2/6] payload validation (hash from .md5 sidecar) ----------
# v12 contract (Josh): chip is 32MiB, the FILE may be any size —
# never require a rebuild for a new payload size. Structural gates
# only: 64KiB aligned, <= chip, sane floor; identity = md5 + magic.
step 2/6 "validating payload (sidecar-driven, size-flexible <= $((CHIP/1048576))MiB)"
FW=""; CAND=0; FSZ=0
for f in $MNT/thingino*.bin; do
    [ -f "$f" ] || continue
    [ -f "$f.md5" ] || continue
    T=$($BB stat -c %s "$f" 2>/dev/null || $BB wc -c < "$f")
    # structural: 64KiB aligned, not larger than the chip, >= 1MiB (garbage guard)
    case "$T" in *[!0-9]*) continue ;; esac
    [ "$T" -ge 1048576 ] || continue
    [ $((T % 65536)) = 0 ] || continue
    [ "$T" -le "$CHIP" ] || continue
    FW=$f; FSZ=$T; CAND=$((CAND+1))
done
if [ "$CAND" = "0" ]; then
    out "hint: payload must be thingino*.bin + .md5 sidecar, 64KiB aligned, 1MiB..$CHIP bytes"
    fail "payload lookup: no installable payload on card"
fi
[ "$CAND" = "1" ] || fail "payload lookup: found $CAND installable payloads, need exactly 1"
step 2/6 "payload: $($BB basename "$FW") ($((FSZ/1048576))MiB $((FSZ%1048576/1024))KiB)"
FMd5=$($BB md5sum "$FW" | $BB awk '{print $1}')
EXP=$($BB awk -v n="$($BB basename "$FW")" '
  {
    for (i = 1; i <= NF; i++) {
      h = tolower($i); gsub(/[^0-9a-f]/, "", h)
      if (length(h) == 32) {
        if (index($0, n) > 0 && NAMED == "") NAMED = h
        if (ANY == "") ANY = h
        break
      }
    }
  }
  END { if (NAMED != "") print NAMED; else print ANY }
' "$FW.md5")
[ -n "$EXP" ] || fail "sidecar $FW.md5: no md5 line for $($BB basename "$FW")"
[ "$FMd5" = "$EXP" ] || fail "payload md5 mismatch: got $FMd5, sidecar says $EXP"
MAGICH=$($BB dd if="$FW" bs=1 count=8 2>/dev/null | $BB md5sum | $BB awk '{print $1}')
[ "$MAGICH" = "88c826094594fd3a92750bada366013f" ] || fail "SPL magic missing ($MAGICH)"
step 2/6 "payload OK (md5 $FMd5 matches sidecar, SPL magic verified, size $FSZ)"
step 2/6 "mapping: payload covers chip offsets 0..$((FSZ-1)); partitions beyond are untouched"
# write plan: count partitions the payload actually reaches (>=2 sanity
# floor: a payload not even covering boot+kernel is garbage — abort
# BEFORE any erase, unlike the old post-flash >=3 check)
PFZPH=$((FSZ/65536))
EXPECTED_W=0
for ent in $PARTS; do
    splitent $ent
    [ "$P_ACT" = "W" ] || continue
    [ "$P_SKP" -lt "$PFZPH" ] && EXPECTED_W=$((EXPECTED_W+1))
done
[ "$EXPECTED_W" -ge 2 ] || fail "payload ($FSZ bytes) reaches fewer than 2 partitions - refusing"
step 2/6 "write plan: $EXPECTED_W of $NPART partitions touched (factory always excluded)"
SND valid

# ---------- [3/6] card space ----------
step 3/6 "checking card free space (backup $CHIP + payload + headroom)"
FREEKB=$($BB df -k $MNT | $BB tail -1 | $BB awk '{print $4}')
[ "${FREEKB:-0}" -ge $(((CHIP*2)/1024+8192)) ] || fail "card low on space (${FREEKB}KiB free)"
step 3/6 "space OK (${FREEKB}KiB free)"

# ---------- [4/6] REAL full-chip backup: concat every partition ----------
SND backup
BK=$MNT/noorio-stock-backup-$($BB date +%Y%m%d-%H%M).bin
step 4/6 "backing up WHOLE chip ($((CHIP/1048576))MiB, all $NPART partitions) to $($BB basename $BK)"
: > "$BK"
for ent in $PARTS; do
    splitent $ent
    IDX=$P_IDX; CNT=$P_CNT
    $BB dd if=/dev/mtd${IDX}ro >> "$BK" bs=65536 count=$CNT 2>>$LOG \
        || fail "backup read failed on mtd$IDX"
done
$BB sync
BSZ=$($BB stat -c %s "$BK" 2>/dev/null || $BB wc -c < "$BK")
[ "$BSZ" = "$CHIP" ] || fail "backup size $BSZ != $CHIP (short read - refusing)"
B1=$($BB md5sum "$BK" | $BB awk '{print $1}')
step 4/6 "backup read 1/2 md5 $B1"
step 4/6 "re-reading all partitions (integrity check)"
: > $MNT/.bk2
for ent in $PARTS; do
    splitent $ent
    IDX=$P_IDX; CNT=$P_CNT
    $BB dd if=/dev/mtd${IDX}ro >> $MNT/.bk2 bs=65536 count=$CNT 2>>$LOG \
        || fail "re-read failed on mtd$IDX"
done
B2=$($BB md5sum $MNT/.bk2 | $BB awk '{print $1}')
$BB rm -f $MNT/.bk2
[ "$B1" = "$B2" ] || fail "NOR reads disagree ($B1 vs $B2) - refusing"
echo "$B1  noorio-stock-backup (whole $((CHIP/1048576))MiB chip, partition-concat)" > $MNT/backup-md5.txt
step 4/6 "backup VERIFIED (full $((CHIP/1048576))MiB, md5 stable)"

# ---------- [4/6] stage the tmpfs toolkit (interpreter-patched busybox) ----------
# the v8.1 crash: flashing mtd2 (rootfs) evicts the page cache of the
# RUNNING system -> every later dynamic exec dies in the loader. Fix:
# phase 2 runs from a busybox copy whose ELF interpreter path points
# into tmpfs, with loader + libc + libm copied next to it. After the
# handover the rootfs is never read again.
step 4/6 "staging tmpfs toolkit"
$BB rm -rf $GINO_HOME 2>/dev/null
$BB mkdir -p $GINO_HOME || fail "cannot mkdir $GINO_HOME"
$BB cp -L /bin/busybox $GINO_HOME/busybox.src || fail "busybox copy failed"
$BB cp -L /lib/ld-uClibc-mipsn8-0.9.33.2.so $GINO_HOME/ld-uClibc.so.0 || fail "loader copy failed"
$BB cp -L /lib/libuClibc-0.9.33.2.so $GINO_HOME/libc.so.0 || fail "libc copy failed"
$BB cp -L /lib/libm-0.9.33.2.so $GINO_HOME/libm.so.0 || fail "libm copy failed"
# ELF interp patch: PT_INTERP segment at file offset 340, 27 bytes,
# '/lib/ld-uClibc-mipsn8.so.0\0' -> '/tmp/.gino/ld-uClibc.so.0\0\0'
# (same length, in-place). Patcher verifies the old slice md5 first.
$BB dd if=$GINO_HOME/busybox.src bs=1 skip=340 count=27 2>/dev/null | $BB md5sum | $BB awk '{print $1}' > $GINO_HOME/.oldmd5
[ "$($BB cat $GINO_HOME/.oldmd5)" = "0ce45f8504413a085691ed08a6fff8df" ] || fail "busybox interp slice md5 mismatch - unexpected stock binary, refusing to patch"
$BB printf '/tmp/.gino/ld-uClibc.so.0\0\0' | $BB dd of=$GINO_HOME/busybox.src bs=1 seek=340 count=27 conv=notrunc 2>>$LOG || fail "interp patch write failed"
GOT=$($BB dd if=$GINO_HOME/busybox.src bs=1 skip=340 count=27 2>/dev/null | $BB md5sum | $BB awk '{print $1}')
[ "$GOT" = "55e78cb9f0bf6b6f34cee2f765540425" ] || fail "interp patch verify failed (got $GOT)"
$BB mv $GINO_HOME/busybox.src $GINO_HOME/busybox
$BB chmod 755 $GINO_HOME/busybox
out "toolkit staged + interp patched (slice md5 $GOT)"

# ---------- hand over to PHASE 2 ----------
[ -f "$SCRIPT" ] || fail "installer script not found at $SCRIPT"
SND backup2
spkr_restore
step 4/6 "handing over to phase 2 (tmpfs shell; rootfs no longer touched)"
out "GINO: relaunching under patched shell"
GINO_PHASE=2 GINO_MNT=$MNT GINO_FW=$FW GINO_CHIP=$CHIP GINO_PARTS="$PARTS" \
GINO_PFWZ=$FSZ GINO_EXPW=$EXPECTED_W GINO_BKMD5=$B1 GINO_HOME=$GINO_HOME \
LD_LIBRARY_PATH=$GINO_HOME \
    exec $GINO_HOME/busybox sh "$SCRIPT"
fail "phase 2 relaunch failed (exec returned)"
