# AnyKernel3 Ramdisk Mod Script
# osm0sis @ xda-developers

## AnyKernel setup
# begin properties
properties() { '
kernel.string=OSS Kernel | POCO X3 NFC
do.devicecheck=1
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=surya
device.name2=karna
supported.versions=11-17
'; } # end properties

## AnyKernel file attributes
# set permissions / ownership for included ramdisk files
boot_attributes() {
    set_perm_recursive 0 0 755 644 "$ramdisk/*";
    set_perm_recursive 0 0 750 750 "$ramdisk/init*" "$ramdisk/sbin";
}

# begin build.prop loader
load_build_props() {
    if [ ! -f "/system/build.prop" ] && [ ! -f "/system_root/system/build.prop" ]; then
        mount /system 2>/dev/null || mount /system_root 2>/dev/null
    fi

    if [ -f "/system/build.prop" ]; then
        SYSTEM_BUILD_PROP="/system/build.prop"
    elif [ -f "/system_root/system/build.prop" ]; then
        SYSTEM_BUILD_PROP="/system_root/system/build.prop"
    fi

    if [ -n "$SYSTEM_BUILD_PROP" ]; then
        PROP_MIUI=$(file_getprop "$SYSTEM_BUILD_PROP" ro.miui.ui.version.code)
    fi
} # end build.prop loader

# begin legacy bootargs patch
patch_legacy_bootargs() {
    ui_print " "

    if [ -n "$PROP_MIUI" ]; then
        ui_print "MIUI $PROP_MIUI detected, defaulting to legacy bootargs"
        patch_cmdline init.is_legacy_ebpf init.is_legacy_ebpf=1
        patch_cmdline init.is_legacy_timestamp init.is_legacy_timestamp=1
        return
    fi

    if [ "$ANDROID_VERSION" -lt 15 ]; then
        ui_print "Enabling legacy eBPF bootarg..."
        patch_cmdline init.is_legacy_ebpf init.is_legacy_ebpf=1
    else
        ui_print "Disabling legacy eBPF bootarg..."
        patch_cmdline init.is_legacy_ebpf init.is_legacy_ebpf=0
    fi

    if [ "$ANDROID_VERSION" -lt 13 ]; then
        ui_print "Enabling legacy timestamp bootarg..."
        patch_cmdline init.is_legacy_timestamp init.is_legacy_timestamp=1
    else
        ui_print "Disabling legacy timestamp bootarg..."
        patch_cmdline init.is_legacy_timestamp init.is_legacy_timestamp=0
    fi
} # end legacy bootargs patch

# Android version strings
if [ -f "$AKHOME/android_ver" ]; then
    ANDROID_VERSION=$(cat "$AKHOME/android_ver")
fi

# shell variables
block="/dev/block/bootdevice/by-name/boot";
is_slot_device=0;
ramdisk_compression=auto;
patch_vbmeta_flag=auto;

# Prompt to back up boot & dtbo before flashing (Vol UP = backup, Vol DOWN = skip)
backup_prompt() {
    local ev ans do_backup dest src ts
    ui_print " "
    ui_print "=============================="
    ui_print " Backup boot & dtbo?"
    ui_print "   Vol UP   : Backup now"
    ui_print "   Vol DOWN : Skip backup"
    ui_print "=============================="
    do_backup=1
    if [ -x /system/bin/getevent ]; then
        ev=$(timeout 15 /system/bin/getevent -qlc 1 2>/dev/null | grep -E "KEY_VOLUME(UP|DOWN)" | head -n1)
        case "$ev" in
            *KEY_VOLUMEUP*)   do_backup=1;;
            *KEY_VOLUMEDOWN*) do_backup=0;;
            *) ui_print "No volume key detected, defaulting to backup...";;
        esac
    else
        ui_print "getevent unavailable, defaulting to backup..."
    fi
    if [ "$do_backup" == "0" ]; then
        ui_print "Skipping backup."
        return
    fi
    ts=$(date +%Y%m%d-%H%M%S)
    if [ -d /sdcard ]; then
        dest="/sdcard/AK3-Backup-$ts"
    elif [ -d /data/media/0 ]; then
        dest="/data/media/0/AK3-Backup-$ts"
    else
        dest="/tmp/AK3-Backup-$ts"
    fi
    mkdir -p "$dest"
    ui_print "Backing up to $dest ..."
    for src in boot dtbo; do
        dd if="/dev/block/bootdevice/by-name/$src" of="$dest/$src.img" 2>/dev/null
        if [ $? == 0 -a -s "$dest/$src.img" ]; then
            ui_print "  $src.img saved"
        else
            ui_print "  Failed to back up $src!"
            rm -f "$dest/$src.img"
        fi
    done
    sync
    ui_print "Backup done: $dest"
}

# Clear dalvik-cache after flashing
clear_dalvik_cache() {
    local mnt
    ui_print " "
    ui_print "Clearing dalvik-cache..."
    for mnt in /data /cache; do
        if ! grep -q " $mnt " /proc/mounts; then
            mount "$mnt" 2>/dev/null
        fi
        mount -o rw,remount "$mnt" 2>/dev/null
        if [ -d "$mnt/dalvik-cache" ]; then
            rm -rf "$mnt/dalvik-cache"/* 2>/dev/null
            sync
            ui_print "  Cleared $mnt/dalvik-cache"
        fi
    done
}

## AnyKernel methods (DO NOT CHANGE)
# import patching functions/variables - see for reference
. tools/ak3-core.sh;

# Apply Image & dts
mv kernels/dtb.img dtb.img
mv kernels/dtbo.img dtbo.img;
mv kernels/Image.gz Image.gz;

## AnyKernel install
backup_prompt;
dump_boot;
load_build_props;
patch_legacy_bootargs;
write_boot;
clear_dalvik_cache;
## end install
