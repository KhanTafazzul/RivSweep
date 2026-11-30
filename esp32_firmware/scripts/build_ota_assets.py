Import("env")
import os
import shutil
import subprocess

def build_ota_assets(source, target, env):
    build_dir = env.subst("$BUILD_DIR")
    firmware_bin = os.path.join(build_dir, "firmware.bin")
    bootloader_bin = os.path.join(build_dir, "bootloader.bin")
    partitions_bin = os.path.join(build_dir, "partitions.bin")
    
    ota_bin = os.path.join(build_dir, "rivsweep-esp32-ota.bin")
    factory_bin = os.path.join(build_dir, "rivsweep-esp32-factory.bin")
    
    # 1. Output wireless OTA binary (clean firmware.bin copy)
    if os.path.exists(firmware_bin):
        shutil.copyfile(firmware_bin, ota_bin)
        print(f"[OTA Script] SUCCESS: Generated wireless OTA binary -> {ota_bin}")
        
    # 2. Output factory merged binary (for one-time initial USB flash at 0x0)
    try:
        framework_dir = env.PioPlatform().get_package_dir("framework-arduinoespressif32")
        boot_app0_bin = os.path.join(framework_dir, "tools", "partitions", "boot_app0.bin")
        
        esptool_pkg = env.PioPlatform().get_package_dir("tool-esptool")
        esptool_exe = os.path.join(esptool_pkg, "esptool.exe") if esptool_pkg else "esptool"
        if not os.path.exists(esptool_exe):
            esptool_exe = os.path.join(esptool_pkg, "esptool.py") if esptool_pkg else "esptool.py"

        cmd = [
            esptool_exe,
            "--chip", "esp32",
            "merge_bin",
            "-o", factory_bin,
            "--flash_mode", "dio",
            "--flash_freq", "40m",
            "--flash_size", "4MB",
            "0x1000", bootloader_bin,
            "0x8000", partitions_bin,
            "0xe000", boot_app0_bin,
            "0x10000", firmware_bin,
        ]
        res = subprocess.run(cmd, capture_output=True, text=True)
        if res.returncode == 0:
            print(f"[OTA Script] SUCCESS: Generated merged factory binary -> {factory_bin}")
        else:
            print(f"[OTA Script] Warning during merge_bin: {res.stderr}")
    except Exception as e:
        print(f"[OTA Script] Warning building factory binary: {e}")

env.AddPostAction("$BUILD_DIR/${PROGNAME}.bin", build_ota_assets)
