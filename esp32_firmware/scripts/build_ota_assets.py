Import("env")
import os
import shutil
import subprocess
import sys


def _resolve_chip_slug(env):
    mcu = str(env.BoardConfig().get("build.mcu", "esp32")).strip().lower()
    if "esp32s3" in mcu:
        return "esp32s3"
    if "esp32c3" in mcu:
        return "esp32c3"
    if "esp32s2" in mcu:
        return "esp32s2"
    if "esp32c6" in mcu:
        return "esp32c6"
    return "esp32"


def _get_pkg_dir_safe(platform, pkg_name):
    try:
        return platform.get_package_dir(pkg_name)
    except Exception:
        return None


def _resolve_esptool_runner(platform):
    for pkg_name in ("tool-esptool", "tool-esptoolpy"):
        pkg_dir = _get_pkg_dir_safe(platform, pkg_name)
        if not pkg_dir:
            continue
        esptool_py = os.path.join(pkg_dir, "esptool.py")
        esptool_exe = os.path.join(pkg_dir, "esptool.exe")
        esptool_bin = os.path.join(pkg_dir, "esptool")
        if os.path.exists(esptool_py):
            return ([sys.executable, esptool_py], pkg_name == "tool-esptool")
        if os.path.exists(esptool_exe):
            return ([esptool_exe], pkg_name == "tool-esptool")
        if os.path.exists(esptool_bin):
            return ([esptool_bin], pkg_name == "tool-esptool")
    return (["esptool"], True)


def build_ota_assets(source, target, env):
    build_dir = env.subst("$BUILD_DIR")
    project_dir = env.subst("$PROJECT_DIR")
    pio_env = env.subst("$PIOENV")
    chip_slug = _resolve_chip_slug(env)

    firmware_bin = os.path.join(build_dir, "firmware.bin")
    bootloader_bin = os.path.join(build_dir, "bootloader.bin")
    partitions_bin = os.path.join(build_dir, "partitions.bin")

    suffix = ""
    if pio_env == "esp32_display_4inch":
        suffix = "-4inch"
    elif pio_env == "esp32_display_7inch":
        suffix = "-7inch"

    ota_name = f"rivsweep-{chip_slug}{suffix}-ota.bin"
    factory_name = f"rivsweep-{chip_slug}{suffix}-factory.bin"
    ota_bin = os.path.join(build_dir, ota_name)
    factory_bin = os.path.join(build_dir, factory_name)

    release_assets_dir = os.path.join(project_dir, "release_assets")
    os.makedirs(release_assets_dir, exist_ok=True)

    # 1. Output wireless OTA binary (clean firmware.bin copy)
    if os.path.exists(firmware_bin):
        shutil.copyfile(firmware_bin, ota_bin)
        shutil.copyfile(ota_bin, os.path.join(release_assets_dir, ota_name))
        print(f"[OTA Script] SUCCESS ({pio_env}): Generated wireless OTA binary -> {ota_bin}")

    # 2. Output merged factory binary (for 0x0 USB flashing)
    try:
        platform = env.PioPlatform()
        framework_dir = platform.get_package_dir("framework-arduinoespressif32")
        boot_app0_bin = os.path.join(framework_dir, "tools", "partitions", "boot_app0.bin")

        runner_cmd, prefer_v5 = _resolve_esptool_runner(platform)

        bootloader_offset = "0x0" if chip_slug in ("esp32s3", "esp32c3", "esp32c6") else "0x1000"
        flash_size = str(env.BoardConfig().get("upload.flash_size", "4MB")).strip() or "4MB"
        flash_mode = str(env.BoardConfig().get("build.flash_mode", "dio")).strip() or "dio"

        v5_args = [
            "--chip", chip_slug,
            "merge-bin",
            "-o", factory_bin,
            "--flash-mode", flash_mode,
            "--flash-freq", "40m",
            "--flash-size", flash_size,
            bootloader_offset, bootloader_bin,
            "0x8000", partitions_bin,
            "0xe000", boot_app0_bin,
            "0x10000", firmware_bin,
        ]
        v4_args = [
            "--chip", chip_slug,
            "merge_bin",
            "-o", factory_bin,
            "--flash_mode", flash_mode,
            "--flash_freq", "40m",
            "--flash_size", flash_size,
            bootloader_offset, bootloader_bin,
            "0x8000", partitions_bin,
            "0xe000", boot_app0_bin,
            "0x10000", firmware_bin,
        ]

        attempts = [v5_args, v4_args] if prefer_v5 else [v4_args, v5_args]
        res = None
        for args in attempts:
            res = subprocess.run(runner_cmd + args, capture_output=True, text=True)
            if res.returncode == 0 and os.path.exists(factory_bin):
                break

        if res is not None and res.returncode == 0 and os.path.exists(factory_bin):
            shutil.copyfile(factory_bin, os.path.join(release_assets_dir, factory_name))
            print(f"[OTA Script] SUCCESS ({pio_env}): Generated merged factory binary -> {factory_bin}")
        else:
            err_msg = (res.stderr or res.stdout) if res is not None else "unknown error"
            print(f"[OTA Script] Warning during merge-bin ({pio_env}): {err_msg}")
    except Exception as e:
        print(f"[OTA Script] Warning building factory binary ({pio_env}): {e}")


env.AddPostAction("$BUILD_DIR/${PROGNAME}.bin", build_ota_assets)
