#!/system/bin/sh
# Dijalankan KernelSU setelah boot selesai.
# 1) Terapkan spoof sistem (nama perangkat, model, chipset) dari sysapply.sh
# 2) Kirim ulang profil GPU/CPU/device per-game dari config.txt ke debug.kaagpu.* (props hilang setelah reboot)

MODDIR=${0%/*}
DIR=/data/adb/kaaspoof
CONF=$DIR/config.txt

until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 2; done
sleep 5

mkdir -p "$DIR"
[ -f "$DIR/sysapply.sh" ] || cp "$MODDIR/sysapply.sh" "$DIR/sysapply.sh"
sh "$DIR/sysapply.sh" boot

# pulihkan nama CPU untuk tulisan di Pengaturan (dibaca hook Pengaturan)
if [ -s "$DIR/chipset.txt" ]; then
  setprop debug.kaaspoofer.chipset "$(cat "$DIR/chipset.txt")"
fi

[ -f "$CONF" ] || exit 0
grep -q '^global=1' "$CONF" || exit 0

# bersihkan props lama
for k in $(getprop | grep -o '^\[debug\.kaagpu\.[^]]*' | tr -d '['); do
  setprop "$k" ''
done

# format baris: pkg|en|socCpu|cpuName|cpuVendor|cpuPlat|cpuHw|glr|glv|vk|vkn|cpuSel|gpuSel|label|db|dm|dmo|dd|devSel|dp|dbd
grep -v '^global=' "$CONF" | while IFS='|' read -r pkg en soc cn cv cp ch glr glv vk vkn cpusel gpusel label db dm dmo dd devsel dp dbd; do
  [ "$en" = "1" ] || continue
  case "$pkg" in
    *.*) ;;
    *) continue ;;
  esac
  set_p() { [ -n "$2" ] && setprop "debug.kaagpu.$1.$pkg" "$2"; }
  set_p r "$glr"; set_p v "$glv"; set_p i "$vk"; set_p n "$vkn"
  set_p c "$soc"; set_p cn "$cn"; set_p cv "$cv"; set_p cp "$cp"; set_p ch "$ch"
  set_p db "$db"; set_p dm "$dm"; set_p dmo "$dmo"; set_p dd "$dd"; set_p dp "$dp"; set_p dbd "$dbd"
done

echo "$(date) service.sh selesai" >> "$DIR/log.txt"
exit 0
