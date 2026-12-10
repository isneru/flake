timeout 20 adb wait-for-device || exit 0
functions=$(adb shell svc usb getFunctions 2>&1 | tr -d '\r')
case $functions in
*rndis* | *ncm*) exit 0 ;;
esac
adb shell svc usb setFunctions rndis
for _ in $(seq 20); do
  ip -br link | grep -q '^enp0s20f0u' && exit 0
  sleep 1
done
echo "phone-tether: asked for rndis, but no tether interface came up (functions were: $functions)" >&2
exit 1
