#!/bin/bash
clear

##复制过来

#################自定义克隆功能函数以及导入patch目录===============
#在02_prepare_package.sh中第二行clear增加如下代码：
#git clone -b main --single-branch https://github.com/ilxp/oR_yaof_build_script.git ./diydata  #结果是./diydata/openwrt/patch
#cd  ./diydata
#git sparse-checkout init --cone 
#git sparse-checkout set openwrt/patch
#rm -rf .git
#rm -rf .github
#rm -rf .gitignore
#rm -rf *.md
#rm -rf *.txt
#rm -rf *.sh
#rm -rf .gitattributes
#rm -rf LICENSE
#cd ..
#并将../patch替换为./diydata/openwrt/data/patch 即可。其余不改变

#第二种  来源https://github.com/Jejz168/OpenWrt
mkdir package/new
function merge_package() {
    # 参数1：分支；参数2：仓库地址；参数3：本地目标目录；后续：要拉取的仓库内路径列表
    # 示例：
    # merge_package master https://github.com/coolsnowwolf/lede.git \
    #     target/linux/generic target/linux/generic/backport-6.18
    # 结果：把仓库里的 target/linux/generic/backport-6.18 移动到本地 target/linux/generic/backport-6.18

    if [[ $# -lt 3 ]]; then
        echo "Syntax error: [$#] [$*]" >&2
        return 1
    fi

    local branch="$1"
    local repo="$2"
    local target_dir="$3"
    shift 3

    local rootdir="$PWD"
    local localdir="$target_dir"
    [ -d "$localdir" ] || mkdir -p "$localdir"

    local tmpdir
    tmpdir="$(mktemp -d)" || return 1

    # 日志只显示 basename，避免出现
    # target/linux/generic/target/linux/generic/backport-6.18
    local show=""
    local p
    for p in "$@"; do
        show="${show:+$show }$(basename "$p")"
    done
    echo "开始下载: $(basename "$repo") -> $target_dir/$show"

    if ! git clone -b "$branch" --depth 1 --filter=blob:none --sparse "$repo" "$tmpdir"; then
        rm -rf "$tmpdir"
        return 1
    fi

    if ! cd "$tmpdir"; then
        rm -rf "$tmpdir"
        return 1
    fi

    if ! git sparse-checkout init --cone; then
        cd "$rootdir" || true
        rm -rf "$tmpdir"
        return 1
    fi

    if ! git sparse-checkout set "$@"; then
        cd "$rootdir" || true
        rm -rf "$tmpdir"
        return 1
    fi

    local folder dest
    for folder in "$@"; do
        dest="$rootdir/$localdir/$(basename "$folder")"
        # 幂等：先删目标，避免 mv 把源目录塞进已存在的同名目录内部
        rm -rf "$dest"
        if ! mv -f "$folder" "$dest"; then
            cd "$rootdir" || true
            rm -rf "$tmpdir"
            return 1
        fi
    done

    cd "$rootdir" || return 1
    rm -rf "$tmpdir"
    return 0
}

##使用函数导入patch
merge_package main https://github.com/ilxp/oR_oprx_build_script.git ./diydata openwrt/patch  #结果是./diydata/patch
#并将../PATCH替换为./diydata/patch 即可。其余不改变。
##使用函数导入data
merge_package main https://github.com/ilxp/oR_oprx_build_script.git ./diydata openwrt/data  #结果是./diydata/data

#================================结束==============================================================
### 基础部分 ###
# 使用 O2 级别的优化
sed -i 's/Os/O2/g' include/target.mk

#修改feeds.conf.default
#sed -i 's/src-git/#src-git/g' feeds.conf.default
#添加为github的库
#sed -i '$asrc-git packages https://github.com/openwrt/packages.git;openwrt-25.12' feeds.conf.default
#sed -i '$asrc-git luci https://github.com/openwrt/luci.git;openwrt-25.12' feeds.conf.default
#sed -i '$asrc-git routing https://github.com/openwrt/routing.git;openwrt-25.12' feeds.conf.default
#sed -i '$asrc-git telephony https://github.com/openwrt/telephony.git;openwrt-25.12' feeds.conf.default

# 更新 Feeds【在build-oprx.sh里中执行】
#./scripts/feeds update -a
#./scripts/feeds install -a

# 获取内核版本【oprx-built里面已经定义】
SUPPORTED_KERNEL="$kernel_version"

current_version=$(sed -n 's/^KERNEL_PATCHVER:=//p' ./target/linux/rockchip/Makefile) # 如 6.12
if [ -z "${current_version}" ]; then
    echo "Error: Failed to extract KERNEL_PATCHVER from ./target/linux/rockchip/Makefile"
    exit 1
fi
if [[ "${SUPPORTED_KERNEL}" != "${current_version}" ]]; then
    echo "##########
      错误：
      编译的内核版本为 ${current_version} ，
      预期的版本为 ${SUPPORTED_KERNEL}
    ##########"
    exit 1
fi
export KERNEL_VERSION="${SUPPORTED_KERNEL}"
echo "KERNEL_VERSION=${SUPPORTED_KERNEL}" | tee -a "$GITHUB_ENV" 

# 移除 SNAPSHOT 标签
#sed -i 's,-SNAPSHOT,,g' include/version.mk
#sed -i 's,-SNAPSHOT,,g' package/base-files/image-config.in
#sed -i '/CONFIG_BUILDBOT/d' include/feeds.mk
#sed -i 's/;)\s*\\/; \\/' include/feeds.mk

# Nginx
sed -i "s/large_client_header_buffers 2 1k/large_client_header_buffers 4 32k/g" feeds/packages/net/nginx-util/files/uci.conf.template
sed -i "s/client_max_body_size 128M/client_max_body_size 2048M/g" feeds/packages/net/nginx-util/files/uci.conf.template
sed -i '/client_max_body_size/a\\tclient_body_buffer_size 8192M;' feeds/packages/net/nginx-util/files/uci.conf.template
sed -i '/client_max_body_size/a\\tserver_names_hash_bucket_size 128;' feeds/packages/net/nginx-util/files/uci.conf.template
sed -i '/ubus_parallel_req/a\        ubus_script_timeout 600;' feeds/packages/net/nginx/files-luci-support/60_nginx-luci-support
sed -ri "/luci-webui.socket/i\ \t\tuwsgi_send_timeout 600\;\n\t\tuwsgi_connect_timeout 600\;\n\t\tuwsgi_read_timeout 600\;" feeds/packages/net/nginx/files-luci-support/luci.locations
sed -ri "/luci-cgi_io.socket/i\ \t\tuwsgi_send_timeout 600\;\n\t\tuwsgi_connect_timeout 600\;\n\t\tuwsgi_read_timeout 600\;" feeds/packages/net/nginx/files-luci-support/luci.locations

# uwsgi
sed -i 's,procd_set_param stderr 1,procd_set_param stderr 0,g' feeds/packages/net/uwsgi/files/uwsgi.init
sed -i 's,buffer-size = 10000,buffer-size = 131072,g' feeds/packages/net/uwsgi/files-luci-support/luci-webui.ini
sed -i 's,logger = luci,#logger = luci,g' feeds/packages/net/uwsgi/files-luci-support/luci-webui.ini
sed -i '$a cgi-timeout = 600' feeds/packages/net/uwsgi/files-luci-support/luci-*.ini
sed -i 's/threads = 1/threads = 2/g' feeds/packages/net/uwsgi/files-luci-support/luci-webui.ini
sed -i 's/processes = 3/processes = 4/g' feeds/packages/net/uwsgi/files-luci-support/luci-webui.ini
sed -i 's/cheaper = 1/cheaper = 2/g' feeds/packages/net/uwsgi/files-luci-support/luci-webui.ini

# rpcd
sed -i 's/option timeout 30/option timeout 60/g' package/system/rpcd/files/rpcd.config
sed -i 's#20) \* 1000#60) \* 1000#g' feeds/luci/modules/luci-base/htdocs/luci-static/resources/rpc.js

### 替换FW4版本 ###
#rm -rf ./package/network/config/firewall4
#merge_package main https://github.com/openwrt/openwrt.git package/network/config package/network/config/firewall4

### 必要的 patches ###
# patch arm64 型号名称
#cp -rf ./diydata/patch/kernel/arm/* ./target/linux/generic/hack-${KERNEL_VERSION}/

# BBRv3
#cp -rf ./diydata/patch/kernel/bbr3/* ./target/linux/generic/backport-${KERNEL_VERSION}/

# LRNG
#cp -rf ./diydata/patch/kernel/lrng/* ./target/linux/generic/hack-${KERNEL_VERSION}/
#echo '
## CONFIG_RANDOM_DEFAULT_IMPL is not set
#CONFIG_LRNG=y
#CONFIG_LRNG_DEV_IF=y
## CONFIG_LRNG_IRQ is not set
#CONFIG_LRNG_JENT=y
#CONFIG_LRNG_CPU=y
## CONFIG_LRNG_SCHED is not set
#CONFIG_LRNG_SELFTEST=y
## CONFIG_LRNG_SELFTEST_PANIC is not set
#' >>./target/linux/generic/config-${KERNEL_VERSION}
# NETKIT
#echo '
#CONFIG_NETKIT=y
#' >>./target/linux/generic/config-${KERNEL_VERSION}

# wg=wireguard-support-hotplug
cp -rf ./diydata/patch/kernel/wg/* ./target/linux/generic/hack-${KERNEL_VERSION}/

# dont wrongly interpret first-time data
echo "net.netfilter.nf_conntrack_tcp_max_retrans=5" >>./package/kernel/linux/files/sysctl-nf-conntrack.conf

# OTHERS
#cp -rf ./diydata/patch/kernel/others/* ./target/linux/generic/pending-${KERNEL_VERSION}/

# luci-app-attendedsysupgrade
#sed -i '/luci-app-attendedsysupgrade/d' feeds/luci/collections/luci-nginx/Makefile  
sed -i 's/+luci-app-attendedsysupgrade//g' feeds/luci/collections/luci-nginx/Makefile

### Fullcone-NAT 部分 ###
# set nf_conntrack_expect_max for fullcone
#wget -qO - https://github.com/openwrt/openwrt/commit/bbf39d07.patch | patch -p1
##echo "net.netfilter.nf_conntrack_helper = 1" >>./package/kernel/linux/files/sysctl-nf-conntrack.conf
# FW4
#mkdir -p package/network/config/firewall4/patches
# custom nft command
#patch -p1 < ./diydata/patch/pkgs/firewall/100-openwrt-firewall4-add-custom-nft-command-support.patch
#cp -f ./diydata/patch/pkgs/firewall/firewall4_patches/*.patch ./package/network/config/firewall4/patches/
# patch LuCI 以支持自定义 nft 规则
#pushd feeds/luci
#patch -p1 <../.././diydata/patch/pkgs/firewall/luci/0004-luci-add-firewall-add-custom-nft-rule-support.patch
#popd

### Shortcut-FE 部分 ###
#cp -rf ./diydata/patch/sfe-v2/package ./package/new/shortcut-fe  #使用sbwml的sfe
#merge_package master https://github.com/coolsnowwolf/lede.git  package/new package/qca/shortcut-fe
git clone https://git.cooluc.com/sbwml/shortcut-fe package/new/shortcut-fe

# patch Kernel 以支持 Shortcut-FE
#952+953
#cp -rf ./diydata/patch/kernel/sfe/* ./target/linux/generic/hack-${KERNEL_VERSION}/
wget -P target/linux/generic/pending-${KERNEL_VERSION}/ https://github.com/coolsnowwolf/lede/raw/master/target/linux/generic/pending-${KERNEL_VERSION}/613-netfilter_optional_tcp_window_check.patch
#952和953采用lede的
wget -P target/linux/generic/hack-${KERNEL_VERSION}/ https://github.com/coolsnowwolf/lede/raw/master/target/linux/generic/hack-${KERNEL_VERSION}/952-add-net-conntrack-events-support-multiple-registrant.patch
wget -P target/linux/generic/hack-${KERNEL_VERSION}/ https://github.com/coolsnowwolf/lede/raw/master/target/linux/generic/hack-${KERNEL_VERSION}/953-net-patch-linux-kernel-to-support-shortcut-fe.patch
pushd feeds/luci
patch -p1 <../.././diydata/patch/pkgs/firewall/luci/0002-luci-app-firewall-add-shortcut-fe-option.patch
popd

### Other Kernel Hack 部分 ###
# make olddefconfig
wget -qO - https://github.com/openwrt/openwrt/commit/c21a3570.patch | patch -p1
#patch -p1 <./diydata/patches/kernel-hack.patch

# igc-fix
wget -P target/linux/x86/patches-${KERNEL_VERSION}/ https://github.com/coolsnowwolf/lede/raw/master/target/linux/x86/patches-${KERNEL_VERSION}/996-intel-igc-i225-i226-disable-eee.patch
# btf
#cp -rf ./diydata/patch/kernel/btf/* ./target/linux/generic/hack-${KERNEL_VERSION}/

### 获取额外的基础软件包 ###
# Disable Mitigations
#关闭 CPU 漏洞缓解 【命令有bug】
#sed -i 's,rootwait,rootwait mitigations=off,g' target/linux/rockchip/image/default.bootscript
#sed -i 's,@CMDLINE@ noinitrd,noinitrd mitigations=off,g' target/linux/x86/image/grub-efi.cfg
#sed -i 's,@CMDLINE@ noinitrd,noinitrd mitigations=off,g' target/linux/x86/image/grub-iso.cfg
#sed -i 's,@CMDLINE@ noinitrd,noinitrd mitigations=off,g' target/linux/x86/image/grub-pc.cfg

#修改为：
# ---- Disable Mitigations关闭 CPU 漏洞缓解 ----
f="target/linux/rockchip/image/default.bootscript"
if [ -f "$f" ] && ! grep -q 'mitigations=off' "$f"; then
	sed -i 's,rootwait,rootwait mitigations=off,g' "$f"
fi

for cfg in grub-efi.cfg grub-iso.cfg grub-pc.cfg; do
	f="target/linux/x86/image/$cfg"
	[ -f "$f" ] || continue
	if grep -q 'mitigations=off' "$f"; then
		continue
	fi
	sed -i 's,@CMDLINE@ noinitrd,@CMDLINE@ noinitrd mitigations=off,' "$f"
done

#sed -i 's/+@KERNEL_DEBUG_INFO_BTF/+vmlinux-btf/' ./package/new/openwrt-einat-ebpf/Makefile
git clone https://github.com/QiuSimons/vmlinux-btf ./package/new/vmlinux-btf

### 获取额外的 LuCI 应用、主题和依赖 ###
# RK
#sed -i '/REQUIRE_IMAGE_METADATA/d' target/linux/rockchip/armv8/base-files/lib/upgrade/platform.sh
#wget https://github.com/coolsnowwolf/lede/raw/refs/heads/master/target/linux/rockchip/patches-${KERNEL_VERSION}/991-arm64-dts-rockchip-add-more-cpu-operating-points-for.patch -O target/linux/rockchip/patches-${KERNEL_VERSION}/991.patch
#wget https://github.com/coolsnowwolf/lede/raw/refs/heads/master/target/linux/rockchip/patches-${KERNEL_VERSION}/992-rockchip-rk3399-overclock-to-2.2-1.8-GHz.patch -O target/linux/rockchip/patches-${KERNEL_VERSION}/992.patch

# 更换 Node.js 版本
rm -rf ./feeds/packages/lang/node
rm -rf ./package/new/feeds_packages_lang_node-prebuilt
git clone https://github.com/sbwml/feeds_packages_lang_node -b packages-25.12 feeds/packages/lang/node

# 更换 golang 版本
rm -rf ./feeds/packages/lang/golang
#git clone https://github.com/sbwml/packages_lang_golang -b 27.x feeds/packages/lang/golang
merge_package master https://github.com/openwrt/packages.git feeds/packages/lang lang/golang

# 获取gn【官方无gn】
rm -rf ./feeds/packages/devel/gn
merge_package master https://github.com/immortalwrt/packages.git feeds/packages/devel devel/gn

# 解决apk安装信任问题
pushd feeds/luci
wget -qO- https://github.com/sbwml/r4s_build_script/raw/refs/heads/master/openwrt/patch/luci/applications/luci-app-package-manager/0001-luci-app-package-manager-support-installing-uploaded.patch | patch -p1
#patch -p1 <../.././diydata/patches/apk-manager-support-installing-uploaded.patch
popd

# mount cgroupv2
#pushd feeds/packages
#patch -p1 <../.././diydata/patch/pkgs/cgroupfs-mount/0001-fix-cgroupfs-mount.patch
#popd
#mkdir -p feeds/packages/utils/cgroupfs-mount/patches
#cp -rf ./diydata/patch/pkgs/cgroupfs-mount/900-mount-cgroup-v2-hierarchy-to-sys-fs-cgroup-cgroup2.patch ./feeds/packages/utils/cgroupfs-mount/patches/
#cp -rf ./diydata/patch/pkgs/cgroupfs-mount/901-fix-cgroupfs-umount.patch ./feeds/packages/utils/cgroupfs-mount/patches/
#cp -rf ./diydata/patch/pkgs/cgroupfs-mount/902-mount-sys-fs-cgroup-systemd-for-docker-systemd-suppo.patch ./feeds/packages/utils/cgroupfs-mount/patches/

# fstool块设备热插拔【解决启动延迟】
wget -qO - https://github.com/coolsnowwolf/lede/commit/8a4db76.patch | patch -p1

# fstools
#rm -rf package/system/fstools
#git clone https://github.com/sbwml/package_system_fstools -b openwrt-25.12 package/system/fstools

# Boost 通用即插即用【已经无效】
#rm -rf ./feeds/packages/net/miniupnpd
#merge_package master https://github.com/openwrt/packages.git feeds/packages/net net/miniupnpd
#mkdir -p feeds/packages/net/miniupnpd/patches
#wget https://github.com/miniupnp/miniupnp/commit/0e8c68d.patch -O feeds/packages/net/miniupnpd/patches/0e8c68d.patch
#sed -i 's,/miniupnpd/,/,g' ./feeds/packages/net/miniupnpd/patches/0e8c68d.patch
#wget https://github.com/miniupnp/miniupnp/commit/21541fc.patch -O feeds/packages/net/miniupnpd/patches/21541fc.patch
#sed -i 's,/miniupnpd/,/,g' ./feeds/packages/net/miniupnpd/patches/21541fc.patch
#wget https://github.com/miniupnp/miniupnp/commit/b78a363.patch -O feeds/packages/net/miniupnpd/patches/b78a363.patch
#sed -i 's,/miniupnpd/,/,g' ./feeds/packages/net/miniupnpd/patches/b78a363.patch
#wget https://github.com/miniupnp/miniupnp/commit/8f2f392.patch -O feeds/packages/net/miniupnpd/patches/8f2f392.patch
#sed -i 's,/miniupnpd/,/,g' ./feeds/packages/net/miniupnpd/patches/8f2f392.patch
#wget https://github.com/miniupnp/miniupnp/commit/60f5705.patch -O feeds/packages/net/miniupnpd/patches/60f5705.patch
#sed -i 's,/miniupnpd/,/,g' ./feeds/packages/net/miniupnpd/patches/60f5705.patch
#wget https://github.com/miniupnp/miniupnp/commit/3f3582b.patch -O feeds/packages/net/miniupnpd/patches/3f3582b.patch
#sed -i 's,/miniupnpd/,/,g' ./feeds/packages/net/miniupnpd/patches/3f3582b.patch
#wget https://github.com/miniupnp/miniupnp/commit/6aefa9a.patch -O feeds/packages/net/miniupnpd/patches/6aefa9a.patch
#sed -i 's,/miniupnpd/,/,g' ./feeds/packages/net/miniupnpd/patches/6aefa9a.patch
#pushd feeds/packages
#patch -p1 <../.././diydata/patch/pkgs/miniupnpd/01-set-presentation_url.patch
#patch -p1 <../.././diydata/patch/pkgs/miniupnpd/02-force_forwarding.patch
#popd
#pushd feeds/luci
#patch -p1 <../.././diydata/patch/pkgs/miniupnpd/luci-upnp-support-force_forwarding-flag.patch
#popd

# sbwml的UPnP【可以用】
rm -rf feeds/{packages/net/miniupnpd,luci/applications/luci-app-upnp}
git clone https://git.cooluc.com/sbwml/miniupnpd feeds/packages/net/miniupnpd -b v2.3.9
git clone https://git.cooluc.com/sbwml/luci-app-upnp feeds/luci/applications/luci-app-upnp -b openwrt-24.10
# 精简 UPnP 菜单名称
sed -i 's#\"title\": \"UPnP IGD \& PCP/NAT-PMP\"#\"title\": \"UPnP\"#g' feeds/luci/applications/luci-app-upnp/root/usr/share/luci/menu.d/luci-app-upnp.json
sed -i 's,UPnP IGD 和 PCP,UPnP,g' feeds/luci/applications/luci-app-upnp/po/zh_Hans/upnp.po

#采用VIKINGYFY的UPnP【没有效果】
#rm -rf feeds/{packages/net/miniupnpd,luci/applications/luci-app-upnp}
#merge_package main https://github.com/VIKINGYFY/packages.git feeds/packages/net miniupnpd
#merge_package main https://github.com/VIKINGYFY/packages.git feeds/luci/applications luci-app-upnp
# 精简 UPnP 菜单名称
#sed -i 's#\"title\": \"UPnP IGD \& PCP\"#\"title\": \"UPnP\"#g' feeds/luci/applications/luci-app-upnp/root/usr/share/luci/menu.d/luci-app-upnp.json
#sed -i 's,UPnP IGD 和 PCP,UPnP,g' feeds/luci/applications/luci-app-upnp/po/zh_Hans/upnp.po

# 动态DNS
sed -i '/boot()/,+2d' feeds/packages/net/ddns-scripts/files/etc/init.d/ddns

# Docker 容器  无法编译成功，使用sbwml的
#rm -rf ./feeds/luci/applications/luci-app-dockerman
#cp -rf ../dockerman/applications/luci-app-dockerman ./feeds/luci/applications/luci-app-dockerman
#sed -i '/auto_start/d' feeds/luci/applications/luci-app-dockerman/root/etc/uci-defaults/luci-app-dockerman
#pushd feeds/packages
#wget -qO- https://github.com/openwrt/packages/commit/e2e5ee69.patch | patch -p1
#wget -qO- https://github.com/openwrt/packages/pull/20054.patch | patch -p1
#popd
#sed -i '/sysctl.d/d' feeds/packages/utils/dockerd/Makefile
#rm -rf ./feeds/luci/collections/luci-lib-docker
#cp -rf ../docker_lib/collections/luci-lib-docker ./feeds/luci/collections/luci-lib-docker
#merge_package master https://github.com/lisaac/luci-lib-docker.git package/new collections/luci-lib-docker

# IPv6 兼容助手
patch -p1 <./diydata/patch/pkgs/odhcp6c/1002-odhcp6c-support-dhcpv6-hotplug.patch
# ODHCPD
#rm -rf ./package/network/services/odhcpd
#merge_package main https://github.com/openwrt/openwrt.git package/network/services package/network/services/odhcpd
#rm -rf ./package/network/ipv6/odhcp6c
#merge_package main https://github.com/openwrt/openwrt.git package/network/ipv6 package/network/ipv6/odhcp6c

# watchcat
#echo > ./feeds/packages/utils/watchcat/files/watchcat.config
# 默认开启 Irqbalance
#sed -i "s/enabled '0'/enabled '1'/g" feeds/packages/utils/irqbalance/files/irqbalance.config

# 默认 shell 为 bash
sed -i 's/\/bin\/ash/\/bin\/bash/g' package/base-files/files/etc/passwd

# default LAN IP
sed -i "s/192.168.1.1/$LAN/g" package/base-files/files/bin/config_generate

# default password【对预设的登录密码进行sha-512加密】
if [ -n "$ROOT_PASSWORD" ]; then
    # sha256 encryption
    default_password=$(openssl passwd -6 $ROOT_PASSWORD)
    sed -i "s|^root:[^:]*:|root:${default_password}:|" package/base-files/files/etc/shadow
fi

# ==========================================
# 修复 J1900 主板 USB 挂起导致的卡死
# ==========================================
#echo "正在寻找并修改 GRUB 模板文件..."

# 兼容 x86 和 arm 架构的所有可能路径
#GRUB_FILES=$(find target/linux/ -name "grub-*.cfg" 2>/dev/null)

#if [ -n "$GRUB_FILES" ]; then
    #for cfg in $GRUB_FILES; do
        # 确保文件存在且未注入过参数
        #if [ -f "$cfg" ] && ! grep -q "usbcore.autosuspend=-1" "$cfg"; then
            # 匹配包含 vmlinuz 的那一行，在行尾追加参数
            #sed -i '/linux.*vmlinuz/s/$/ usbcore.autosuspend=-1 intel_iommu=off/' "$cfg"
            #echo "✅ 已向 $(basename $cfg) 成功注入防死锁参数"
        #fi
    #done
#else
    #echo "⚠️ 未找到 GRUB 模板文件！"
#fi

# ============支持中文主机名称==============================
# =====ssh终端里的中文（由 BusyBox 控制）===【缺点：会导致第一次启动3-5分钟等待】
# 1. 修复 BusyBox Kconfig 配置 (使用多行范围匹配)
# Fancy shell prompts（Shell 提示符解析 \h 的关键）
#sed -i '/config BUSYBOX_DEFAULT_FEATURE_EDITING_FANCY_PROMPT/,/default/s/default .*/default y/' package/utils/busybox/Config-defaults.in
# 2.开启 Unicode 总开关、宽字符
#sed -i '/config BUSYBOX_DEFAULT_UNICODE_SUPPORT/,/default/s/default .*/default y/' package/utils/busybox/Config-defaults.in
#sed -i '/config BUSYBOX_DEFAULT_UNICODE_WIDE_WCHARS/,/default/s/default .*/default y/' package/utils/busybox/Config-defaults.in
# 3.强制关闭环境变量检查（防止没设置 LANG 时中文变问号）
##sed -i '/config BUSYBOX_DEFAULT_FEATURE_CHECK_UNICODE_IN_ENV/,/default/s/default .*/default n/' package/utils/busybox/Config-defaults.in
# 4.强制设置 Unicode 范围限制为 0（0支持所有字符）
#sed -i '/config BUSYBOX_DEFAULT_LAST_SUPPORTED_WCHAR/,/default/s/default .*/default 0/' package/utils/busybox/Config-defaults.in
#echo "==== 检查 BusyBox Unicode 配置 ===="
# 使用 -A 1 连同下一行的 default 值一起打印，验证是否修改成功
#grep -A 1 -E "^config BUSYBOX_DEFAULT_(UNICODE_SUPPORT|FEATURE_CHECK_UNICODE_IN_ENV|UNICODE_WIDE_WCHARS|LAST_SUPPORTED_WCHAR|FEATURE_EDITING_FANCY_PROMPT)" package/utils/busybox/Config-defaults.in
#grep -A 2 -E "^config BUSYBOX_DEFAULT_(UNICODE_SUPPORT|FEATURE_CHECK_UNICODE_IN_ENV|UNICODE_WIDE_WCHARS|LAST_SUPPORTED_WCHAR|FEATURE_EDITING_FANCY_PROMPT)" package/utils/busybox/Config-defaults.in | grep "default"
#echo "===================================="

#======网页上luci的中文支持====
# 1. 修改 LuCI 前端，放开主机名校验
SYSTEM_JS=$(find feeds/ -name "system.js" -path "*/resources/view/system/*" | head -n 1)
if [ -n "$SYSTEM_JS" ]; then
    sed -i "s/o.datatype = 'hostname';/o.datatype = 'string';/g" "$SYSTEM_JS"
fi

# 2. 修改 LuCI 全局校验库，允许中文
VALIDATION_JS=$(find feeds/ -name "validation.js" -path "*/resources/*" | head -n 1)
if [ -n "$VALIDATION_JS" ]; then
    # 极其稳妥的替换：直接找到主机名校验所依赖的字符集，把中文加进去
    sed -i 's/a-zA-Z0-9_/a-zA-Z0-9_\\u4e00-\\u9fa5/g' "$VALIDATION_JS"
    echo "已修改 validation.js 允许主机名包含中文字符"
fi

# 3. 修改 DHCP 页面，放开所有主机名校验（包含静态租约和 DNS 主机记录）【不修改，即使修改会导致dnsmasq不认】
# ---------------------------------------------------------
#DHCP_JS=$(find feeds/ package/ -name "dhcp.js" -path "*network*" | head -n 1)
#if [ -n "$DHCP_JS" ]; then
    #echo "找到 DHCP 页面文件: $DHCP_JS"
    # 替换：不管变量名叫 so、o 还是 s，只要调用了 validateHostname，就统统改成 string
    #sed -i "s/\.validate = validateHostname;/.datatype = 'string';/g" "$DHCP_JS"
    # 兼容可能直接写死的数据类型
    #sed -i "s/\.datatype = 'hostname';/.datatype = 'string';/g" "$DHCP_JS"
    #echo "已修改 dhcp.js，禁用所有 validateHostname 校验"
#else
    #echo "未找到 dhcp.js 文件，请检查 feeds 路径！"
#fi
# ============中文主机名结束==============================

# 移除 OpenWrt 25.12 默认的 APK 替换提示，保持 SSH 登录干净
rm -f package/base-files/files/etc/profile.d/apk-cheatsheet.sh

# 使用 TEO CPU 空闲调度器
CONFIG_CONTENT='
CONFIG_CPU_IDLE_GOV_MENU=n
CONFIG_CPU_IDLE_GOV_TEO=y
'
# 查找所有与内核相关的配置文件并将这些配置项追加到文件末尾
find ./target/linux/ -name "config-${KERNEL_VERSION}" | xargs -I{} sh -c "echo '$CONFIG_CONTENT' | tee -a {} > /dev/null"

### 最后的收尾工作 ###
rm -rf .config
sed -i 's,CONFIG_WERROR=y,# CONFIG_WERROR is not set,g' target/linux/generic/config-${KERNEL_VERSION}

#./scripts/feeds update -i
#./scripts/feeds install -a

#exit 0
