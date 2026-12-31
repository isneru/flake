if command -v nvidia-offload >/dev/null; then
  for card in /sys/bus/pci/devices/*; do
    if [[ $(<"$card/vendor") == 0x10de && $(<"$card/class") == 0x03* ]]; then
      device=$(<"$card/device")
      export __NV_PRIME_RENDER_OFFLOAD=1
      export __NV_PRIME_RENDER_OFFLOAD_PROVIDER=NVIDIA-G0
      export __GLX_VENDOR_LIBRARY_NAME=nvidia
      export __VK_LAYER_NV_optimus=NVIDIA_only
      export MESA_VK_DEVICE_SELECT="10de:${device#0x}"
      export MESA_VK_DEVICE_SELECT_FORCE_DEFAULT_DEVICE=1
      break
    fi
  done
fi

exec gamemoderun "$@"
