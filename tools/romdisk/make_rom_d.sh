#!/bin/sh
# Build "ROM D" (unofficial): the EX105B ROM set with the Master Disk v1.12 programs.
# Inputs are the owner's own files; nothing copyrighted is stored in this repository.
#
#   sh tools/romdisk/make_rom_d.sh <IC03.bin> <IC04.bin> <IC05.bin> <masterdisk_dir> <masterdisk.img> <work_dir>
#
#   masterdisk_dir : the files of the Master Disk v1.12 (TOOLKIT.CMD, *.EXP, LAUNCH.CMD, ...)
#   masterdisk.img : the same disk as an image (for the file dates)
# Needs: python3, UPX (Ubuntu: apt-get install upx-ucl; tested with 4.2.2),
#        and for the check: pip install unicorn
set -eu
here=$(cd "$(dirname "$0")" && pwd)
ic03=$1 ic04=$2 ic05=$3 md=$4 mdimg=$5 work=$6
dumps="--ic03 $ic03 --ic04 $ic04 --ic05 $ic05"
progs="TOOLKIT.CMD BB.EXP NAVIGATE.EXP CALC.EXP CONTROL.EXP DATEBOOK.EXP FILE.EXP PHONE.EXP WORD.EXP"
plain="LAUNCH.CMD PBUFFER.SYS AUTOEXEC.BAT"
mkdir -p "$work/packed"
python3 "$here/romdisk.py" extract $dumps --out "$work/files"
for f in $progs; do
    b=${f%.*}
    cp "$md/$f" "$work/packed/$b.EXE"
    upx -q --8086 --best "$work/packed/$b.EXE" >/dev/null
    mv "$work/packed/$b.EXE" "$work/packed/$f"
    python3 "$here/upx_verify.py" "$work/packed/$f" "$md/$f"      # must print IDENTICAL
    cp "$work/packed/$f" "$work/files/$f"
done
for f in $plain; do cp "$md/$f" "$work/files/$f"; done
python3 "$here/manifest_dates.py" "$work/files/manifest.json" "$mdimg" $progs $plain
python3 "$here/romdisk.py" build $dumps --files "$work/files" --manifest "$work/files/manifest.json" --out "$work/rom_d"
