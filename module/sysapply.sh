#!/system/bin/sh
# Spoof sistem: nama perangkat, model, pabrikan, dan info chipset.
# ro.hardware, ro.product.device/board/name TIDAK pernah disentuh.
# ro.board.platform HANYA diubah kalau kamu aktifkan manual (lihat PLATFORM_FLAG),
# karena prop ini pernah bikin HP masuk fastboot.
#   boot  : dipanggil service.sh setelah boot selesai
#   apply : dipanggil WebUI setelah Simpan, lalu framework di-restart (mulai ulang lunak)
DIR=/data/adb/kaaspoof
CONF=$DIR/sys.conf
ORIG=$DIR/orig.conf
LOG=$DIR/log.txt
PLATFORM_FLAG=$DIR/platform_on
MODE=${1:-apply}
RP=$(command -v resetprop); [ -n "$RP" ] || RP=resetprop
FIELDS="maker model devname marketname socmodel socmaker platform"
PARTS="ro.product. ro.product.system. ro.product.vendor. ro.product.odm. ro.product.product. ro.product.system_ext."

keys_for() {
  case "$1" in
    maker)      for p in $PARTS; do printf '%smanufacturer ' "$p"; done ;;
    model)      for p in $PARTS; do printf '%smodel ' "$p"; done ;;
    devname)    printf 'hw.device.name ' ;;
    marketname) printf 'ro.product.marketname ro.config.marketing_name ro.vivo.market.name ro.product.vendor.marketname ' ;;
    socmodel)   printf 'ro.soc.model ro.vendor.soc.model ro.vendor.se.chip.model ro.vendor.qti.soc_model ro.vendor.qti.soc_name ro.vendor.qti.soc_id ro.vendor.soc.model.external_name ro.vendor.soc.model.part_name ' ;;
    socmaker)   printf 'ro.soc.manufacturer ro.vendor.soc.manufacturer ro.hardware.soc.manufacturer ' ;;
    platform)   [ -f "$PLATFORM_FLAG" ] && printf 'ro.board.platform ' ;;
  esac
}
cget() { grep "^$2=" "$1" 2>/dev/null | head -n 1 | cut -d= -f2-; }
mkdir -p "$DIR"

# Simpan identitas asli sekali, sebelum spoof apa pun diterapkan.
if [ ! -f "$ORIG" ]; then
  : > "$ORIG"
  for f in maker model devname marketname socmodel socmaker; do
    set -- $(keys_for "$f")
    echo "$f=$(getprop "$1")" >> "$ORIG"
  done
  echo "platform=$(getprop ro.board.platform)" >> "$ORIG"
fi
grep -q '^platform=' "$ORIG" || echo "platform=$(getprop ro.board.platform)" >> "$ORIG"

ON=$(cget "$CONF" on)
[ "$ON" = "1" ] || ON=0
{
  echo "=== $(date) sysapply mode=$MODE on=$ON label=$(cget "$CONF" label) platform_flag=$([ -f "$PLATFORM_FLAG" ] && echo 1 || echo 0) ==="
  for f in maker model devname marketname socmodel socmaker platform; do
    v=""
    [ "$ON" = "1" ] && v=$(cget "$CONF" "$f")
    [ -n "$v" ] || v=$(cget "$ORIG" "$f")
    [ -n "$v" ] || continue
    for k in $(keys_for "$f"); do $RP "$k" "$v"; done
  done
  echo "model=$(getprop ro.product.model) maker=$(getprop ro.product.manufacturer) devname=$(getprop hw.device.name) soc=$(getprop ro.soc.model) platform=$(getprop ro.board.platform)"
} >> "$LOG" 2>&1

if [ "$MODE" = "apply" ]; then
  setprop ctl.restart zygote
  setprop ctl.restart zygote_secondary 2>/dev/null
fi
exit 0
