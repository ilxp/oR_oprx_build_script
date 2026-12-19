#!/bin/bash

#sed -i 's/O2/O2 -march=x86-64-v2/g' include/target.mk

# libsodium
sed -i 's,no-mips16 no-lto,no-mips16,g' feeds/packages/libs/libsodium/Makefile

echo '#!/bin/sh
# Put your custom commands here that should be executed once
# the system init finished. By default this file does nothing.

if [ ! -s /tmp/sysinfo/model ] || grep -qiE "Default string|To be filled|System manufacturer|Type2" /tmp/sysinfo/model 2>/dev/null; then
    echo "Standard PC" > /tmp/sysinfo/model
fi

PSTATE_STATUS_FILE="/sys/devices/system/cpu/intel_pstate/status"
if [ -f "$PSTATE_STATUS_FILE" ]; then
    if [ "$(cat "$PSTATE_STATUS_FILE")" = "passive" ]; then
        echo "active" > "$PSTATE_STATUS_FILE"
    fi
    for cpu_gov in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
        [ -f "$cpu_gov" ] && echo "powersave" > "$cpu_gov"
    done
    for cpu_epp in /sys/devices/system/cpu/cpu*/cpufreq/energy_performance_preference; do
        [ -f "$cpu_epp" ] && echo "balance_performance" > "$cpu_epp"
    done
fi

exit 0
' > ./package/base-files/files/etc/rc.local

#Vermagic
#latest_version="$(curl -s https://github.com/openwrt/openwrt/tags | grep -Eo "v[0-9\.]+\-*r*c*[0-9]*.tar.gz" | sed -n '/[2-9][5-9]/p' | sed -n 1p | sed 's/v//g' | sed 's/.tar.gz//g')"
#latest_version="$(curl -s https://api.github.com/repos/openwrt/openwrt/tags | grep -Eo "v25.12.+[0-9\.]" | head -n 1 | sed 's/v//g')"
#wget https://downloads.openwrt.org/releases/${latest_version}/targets/x86/64/profiles.json
#jq -r '.linux_kernel.vermagic' profiles.json >.vermagic
#sed -i -e 's/^\(.\).*vermagic$/\1cp $(TOPDIR)\/.vermagic $(LINUX_DIR)\/.vermagic/' include/kernel-defaults.mk

# 预配置一些插件
# cp -rf ./diydata/PATCH/files ./files  #不用了，已经复制到我自己的data里面了。99-zam已经在defaul设置好了

#######OprX的相关优化#######
#一、定义克隆功能函数
#第一种
#git clone -b 分支 --single-branch 仓库地址 到本地目录（如：package/文件名 #文件名不能相同）
#cd  package/文件名  #主注意目录级别（此处为二级，退出为cd ../..  一级：./diydata  退出为 cd ..  三级 package/文件名1/文件名2 退出为cd ../../..）
#git sparse-checkout init --cone 
#git sparse-checkout set 目标文件  #可以一级或者二级，三级，多个目录用空格隔开。注意是连上级目录一起。
#cd ../..  #退出本地目录（）

#第二种  来源https://github.com/Jejz168/OpenWrt
#mkdir package/new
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

#二、导入自己data目录数据配置 （注意结果是./diydata/openwrt/data）
merge_package main https://github.com/ilxp/oR_oprx_build_script ./diydata openwrt/data   #注意结果是./diydata/data）

#相关配置文件	
cp -rf ./diydata/data/files ./package/base-files/
#cp -rf ./diydata/data/files  files
#自定义app
#cp -rf ./diydata/data/app/*  ./
#初始化文件

#克隆default-settings
merge_package master https://github.com/QiuSimons/OpenWrt-Add.git package/new apps/system-addon
# 注释掉不需要的安装行【已经在data/files/etc/hotplug.d下的三个目录有对应文件，比他更好】
SED_FILE="package/new/system-addon/Makefile"
# 删除 init.d 安装目录和脚本安装行
sed -i '/INSTALL_DIR.*\/etc\/init\.d/d' "$SED_FILE"
sed -i '/INSTALL_BIN.*\/etc\/init\.d\//d' "$SED_FILE"
# 删除 hotplug.d/net 安装目录和脚本安装行
sed -i '/INSTALL_DIR.*\/etc\/hotplug\.d\/net/d' "$SED_FILE"
sed -i '/INSTALL_BIN.*\/etc\/hotplug\.d\/net\//d' "$SED_FILE"
# 删除 hotplug.d/block 安装目录和脚本安装行
sed -i '/INSTALL_DIR.*\/etc\/hotplug\.d\/block/d' "$SED_FILE"
sed -i '/INSTALL_BIN.*\/etc\/hotplug\.d\/block\//d' "$SED_FILE"
# 删除 postinst / prerm 里对调优 init 脚本的 enable / disable
sed -i '/\/etc\/init\.d\/.*enable/d' "$SED_FILE"
sed -i '/\/etc\/init\.d\/.*disable/d' "$SED_FILE"

#复制default-settings文件
cp -f ./diydata/data/default-settings-oR-oprx package/new/system-addon/files/zzz-default-settings

# ================= 预先下载第三方源 Key 并打包进固件 =================
echo -e "\n${GREEN_COLOR}Downloading custom feed keys...${RES}"
mkdir -p package/base-files/files/etc/apk/keys

# 通用下载函数：失败时重试，空文件则报错
download_key() {
    local url="$1"
    local dest="$2"
    local name="$3"
    # 使用 curl，它处理重定向和 SSL 通常更稳定，并设置重试和超时
    if ! curl -fsSL --retry 3 --connect-timeout 10 --max-time 60 -o "$dest" "$url"; then
        echo "Error: ${name} download failed from ${url}" >&2
        return 1
    fi
    if [ ! -s "$dest" ]; then
	    echo -e "\n${RED_COLOR}Error: ${name} file is empty, probably invalid!${RES}" >&2
        rm -f "$dest"
        return 1
    fi
    echo -e "${GREEN_COLOR}Key ${name} loaded successfully ($(wc -c < "$dest") bytes).${RES}"
}

# 依次下载，任何一个失败都会在编译日志中明确报错
download_key "https://qiusimons.github.io/OpenWrt-Add/keys/custom-feed.rsa.pub" \
              "package/base-files/files/etc/apk/keys/qiusimons-feed.pub" \
              "qiusimons-feed.pub" || exit 1

download_key "https://opkg.cooluc.com/key-build.pem" \
              "package/base-files/files/etc/apk/keys/cooluc-feed.pub" \
              "cooluc-feed.pub" || exit 1

download_key "https://down.dllkids.xyz/openwrt-feed/keys/dllkids-feed.pub.pem" \
              "package/base-files/files/etc/apk/keys/dllkids-feed.pub" \
              "dllkids-feed.pub" || exit 1
# ========================================================================

#三、编译出错的########


#四、系统优化########

#修改package/kernel/linux/modules
rm -rf package/kernel/linux/modules/hwmon.mk  
#rm -rf package/kernel/linux/modules/netsupport.mk   #tcp-bbr为tcp-bbr3
cp -rf ./diydata/data/modules-6.12/hwmon.mk  ./package/kernel/linux/modules/
#cp -rf ./diydata/data/modules-6.12/netsupport.mk ./package/kernel/linux/modules/

#直接采用QiuSimons仓库的单独bbrV3
merge_package master https://github.com/QiuSimons/OpenWrt-Add.git  package/new apps/tcp-bbr3

# 1、kenrel Vermagic  杂交用上面yaof的
sed -ie 's/^\(.\).*vermagic$/\1cp $(TOPDIR)\/.vermagic $(LINUX_DIR)\/.vermagic/' include/kernel-defaults.mk
#grep HASH target/linux/generic//kernel-6.12 | awk -F'HASH-' '{print $2}' | awk '{print $1}' | md5sum | awk '{print $1}' > .vermagic
grep HASH target/linux/generic/kernel-$kernel_version | awk -F'HASH-' '{print $2}' | awk '{print $1}' | md5sum | awk '{print $1}' > .vermagic

# 2、Optimization level -O2 or O3 
#sed -i 's/Os/O2/g' include/target.mk
#sed -i 's/Os/O2 -march=x86-64-v2/g' include/target.mk
sed -i 's/Os/O2 -mtune=generic/g' include/target.mk
#sed -i 's/Os/O3 -mtune=generic/g' include/target.mk  #sbwml已经降级O2

# 3、Fix x86 - CONFIG_ALL_KMODS  已在hwmon.mk 修了
#sed -i 's/hwmon, +PACKAGE_kmod-thermal:kmod-thermal/hwmon/g' package/kernel/linux/modules/hwmon.mk

# 4、固件版本号(21.3.2 %y : 年份的最后两位数字)  已经引用只脚本build-oprx.sh
#build_date=$(TZ=UTC-8 date +'%Y%m%d%H')  #这个引用要带{}，即${build_date} 
#short_date=$(TZ=UTC-8 date +'%y.%m.%d' | awk -F. '{print $1"."$2+0"."$3+0}') #24年1月1日：24.1.1
#short_date=$(TZ=UTC-8 date +'%y.%-m.%-d') #24年1月1日：24.1.1

# 引用主脚本 build-oprx.sh 万一主脚本不存在或者单独运行时兜底取当前时间
build_date="${build_date:-$(TZ=UTC-8 date +'%Y%m%d%H')}"
short_date="${short_date:-$(TZ=UTC-8 date +'%y.%-m.%-d')}"  #26.10.1

# oR系列需要获取官方版本号
#latest_release="$(curl -s https://api.github.com/repos/openwrt/openwrt/tags | grep -Eo "v25.12.+[0-9\.]" | head -n 1 | sed 's/v//g')"
latest_release="$(curl -s https://github.com/openwrt/openwrt/tags | grep -Eo "v[0-9\.]+\-*r*c*[0-9]*.tar.gz" | sed -n '/[2-9][5-9]/p' | sed -n 1p | sed 's/v//g' | sed 's/.tar.gz//g')" 

#sed -i -e "/\(# \)\?REVISION:=/c\REVISION:=${short_date}" -e '/VERSION_CODE:=/c\VERSION_CODE:=$(REVISION)' include/version.mk   #修改%c，apk后，VERSION_CODE不能是26.10.1，只能26101

# apk 不接受特殊字符了
# 从锁定的 build_date 截取后 6 位（yymmdd），不再调用 date
REVISION_APK="${build_date:2:6}"    # 2026100105 → 261001
sed -i -e "/\(# \)\?REVISION:=/c\REVISION:=${REVISION_APK}" \
       -e '/VERSION_CODE:=/c\VERSION_CODE:=$(REVISION)' \
       include/version.mk    #此时%c  显示261001，后续继续显示26.10.1 只能调用${short_date}

sed -i "s#^DISTRIB_DESCRIPTION=.*#DISTRIB_DESCRIPTION='oR$latest_release built by ilxp@${build_date}'#g" package/base-files/files/etc/openwrt_release   #原文是单引号
sed -i "s#^OPENWRT_RELEASE=\".*\"#OPENWRT_RELEASE=\"oR$latest_release built by ilxp@${build_date}\"#g" package/base-files/files/usr/lib/os-release     #原文是双引号

#不修改发布号。
#sed -i -e "/\(# \)\?REVISION:=/c\REVISION:=${short_date}" -e '/VERSION_CODE:=/c\VERSION_CODE:=$(REVISION)' include/version.mk  
#sed -i "s#^DISTRIB_DESCRIPTION=.*#DISTRIB_DESCRIPTION='oR$latest_release built by ilxp@${build_date}'#g" package/base-files/files/etc/openwrt_release   #原文是单引号
#sed -i "s#^OPENWRT_RELEASE=\".*\"#OPENWRT_RELEASE=\"oR$latest_release built by ilxp@${build_date}\"#" package/base-files/files/usr/lib/os-release     #原文是双引号

# 固件的命名格式：。
#去掉版本号 openwrt-23.05.2-x86-64或者openwrt-23.05-snapshot-r0-60e49cf-x86-64改为openwrt-x86-64
#sed -i 's/IMG_PREFIX:=\$(VERSION_DIST_SANITIZED)-\$(IMG_PREFIX_VERNUM)\$(IMG_PREFIX_VERCODE)\$(IMG_PREFIX_EXTRA)/IMG_PREFIX:=$(VERSION_DIST_SANITIZED)-/g' include/image.mk
sed -i 's/\$(IMG_PREFIX_VERNUM)\$(IMG_PREFIX_VERCODE)\$(IMG_PREFIX_EXTRA)//g' include/image.mk

#采用kiddin9大神的gpsysupgrade升级方式：https://github.com/ilxp/openwrt-gpsysupgrade-kiddin9：
#格式：10.23.2024-oprx-oD-x86-64-generic-squashfs-combined-efi.img.gz   #oD是固件分类标签
#sed -i 's/IMG_PREFIX:=$(VERSION_DIST_SANITIZED)/IMG_PREFIX:=$(shell date +%m.%d.%Y)-oprx-oR/g' include/image.mk

# 5、修改登陆ip以及主机名
#sed -i "s/192.168.1.1/192.168.8.1/" package/base-files/files/bin/config_generate
sed -i "s/OpenWrt/OprX/g" package/base-files/files/bin/config_generate
# 修改主机名openwrt为OprX （将系统所有包含openwrt改为oprx，慎用）
#sed -i "s/OpenWrt/OprX/g" package/base-files/files/bin/config_generate package/base-files/image-config.in config/Config-images.in Config.in include/u-boot.mk include/version.mk package/network/config/wifi-scripts/files/lib/wifi/mac80211.sh || true

# 6、内核版本（尽量不要修改，好komd）
#sed -i 's/KERNEL_PATCHVER:=5.15/KERNEL_PATCHVER:=6.1/g' target/linux/x86/Makefile

# 7、网络连接数
#sed -i 's/net.netfilter.nf_conntrack_max=16384/net.netfilter.nf_conntrack_max=65535/g' package/kernel/linux/files/sysctl-nf-conntrack.conf
echo -e "\nnet.netfilter.nf_conntrack_max=65535" >> package/kernel/linux/files/sysctl-nf-conntrack.conf

# 8、修复依赖
sed -i 's/PKG_HASH.*/PKG_HASH:=skip/' feeds/packages/utils/containerd/Makefile

# 8、Fix mt76 wireless driver
pushd package/kernel/mt76
sed -i '/mt7662u_rom_patch.bin/a\\techo mt76-usb disable_usb_sg=1 > $\(1\)\/etc\/modules.d\/mt76-usb' Makefile
popd

# 9、kiddin9大神的####for openwrt
#sed -i 's/Os/O2/g' include/target.mk
#sed -i 's/=bbr/=cubic/' package/kernel/linux/files/sysctl-tcp-bbr.conf
#for X—86
sed -i 's/kmod-r8169/kmod-r8168/' target/linux/x86/image/64.mk

##10、Jejz168大神优化 for 23.05
# 设置ttyd免帐号登录
sed -i 's/\/bin\/login/\/bin\/login -f root/' feeds/packages/utils/ttyd/files/ttyd.config

# 精简 UPnP 菜单名称
sed -i 's#\"title\": \"UPnP IGD \& PCP/NAT-PMP\"#\"title\": \"UPnP\"#g' feeds/luci/applications/luci-app-upnp/root/usr/share/luci/menu.d/luci-app-upnp.json
sed -i 's,UPnP IGD 和 PCP,UPnP,g' feeds/luci/applications/luci-app-upnp/po/zh_Hans/upnp.po

# 优化socat中英翻译
sed -i 's/仅IPv6/仅 IPv6/g' package/feeds/luci/luci-app-socat/po/zh_Hans/socat.po 

#samba解除root限制
sed -i 's/invalid users = root/#&/g' feeds/packages/net/samba4/files/smb.conf.template

# 修复上移下移按钮翻译
sed -i 's/<%:Up%>/<%:Move up%>/g' feeds/luci/modules/luci-compat/luasrc/view/cbi/tblsection.htm
sed -i 's/<%:Down%>/<%:Move down%>/g' feeds/luci/modules/luci-compat/luasrc/view/cbi/tblsection.htm

# ddns - fix boot
sed -i '/boot()/,+2d' feeds/packages/net/ddns-scripts/files/etc/init.d/ddns

# nlbwmon - disable syslog
sed -i 's/stderr 1/stderr 0/g' feeds/packages/net/nlbwmon/files/nlbwmon.init

# nlbwmon
sed -i 's/services/network/g' feeds/luci/applications/luci-app-nlbwmon/root/usr/share/luci/menu.d/luci-app-nlbwmon.json
sed -i 's/services/network/g' feeds/luci/applications/luci-app-nlbwmon/htdocs/luci-static/resources/view/nlbw/config.js

# 修复procps-ng-top导致首页cpu使用率无法获取
sed -i 's#top -n1#\/bin\/busybox top -n1#g' feeds/luci/modules/luci-base/root/usr/share/rpcd/ucode/luci

# 最大连接数修改为65535
#sed -i '/customized in this file/a net.netfilter.nf_conntrack_max=65535' package/base-files/files/etc/sysctl.conf

# 报错修复
#sed -i 's/+libpcre/+libpcre2/g' package/feeds/telephony/freeswitch/Makefile

# 补充 firewall4 luci 中文翻译
cat >> "feeds/luci/applications/luci-app-firewall/po/zh_Hans/firewall.po" <<-EOF
	
	msgid ""
	"Custom rules allow you to execute arbitrary nft commands which are not "
	"otherwise covered by the firewall framework. The rules are executed after "
	"each firewall restart, right after the default ruleset has been loaded."
	msgstr ""
	"自定义规则允许您执行不属于防火墙框架的任意 nft 命令。每次重启防火墙时，"
	"这些规则在默认的规则运行后立即执行。"
	
	msgid ""
	"Applicable to internet environments where the router is not assigned an IPv6 prefix, "
	"such as when using an upstream optical modem for dial-up."
	msgstr ""
	"适用于路由器未分配 IPv6 前缀的互联网环境，例如上游使用光猫拨号时。"

	msgid "NFtables Firewall"
	msgstr "NFtables 防火墙"

	msgid "IPtables Firewall"
	msgstr "IPtables 防火墙"
EOF

# 修正部分从第三方仓库拉取的软件 Makefile 路径问题
find package/*/ -maxdepth 2 -path "*/Makefile" | xargs -i sed -i 's/..\/..\/luci.mk/$(TOPDIR)\/feeds\/luci\/luci.mk/g' {}
find package/*/ -maxdepth 2 -path "*/Makefile" | xargs -i sed -i 's/..\/..\/lang\/golang\/golang-package.mk/$(TOPDIR)\/feeds\/packages\/lang\/golang\/golang-package.mk/g' {}
find package/*/ -maxdepth 2 -path "*/Makefile" | xargs -i sed -i 's/PKG_SOURCE_URL:=@GHREPO/PKG_SOURCE_URL:=https:\/\/github.com/g' {}
find package/*/ -maxdepth 2 -path "*/Makefile" | xargs -i sed -i 's/PKG_SOURCE_URL:=@GHCODELOAD/PKG_SOURCE_URL:=https:\/\/codeload.github.com/g' {}

###############二、相关luci应用#############################
#一）、主题
#1）argon主题（lede分支适合lean的lede是lu18）
rm -rf package/new/luci-theme-argon
rm -rf feeds/luci/themes/luci-theme-argon
git clone -b master https://github.com/jerrykuku/luci-theme-argon.git package/diy/luci-theme-argon

#2）修改 argon 为默认主题
sed -i '/set luci.main.mediaurlbase=\/luci-static\/bootstrap/d' feeds/luci/themes/luci-theme-bootstrap/root/etc/uci-defaults/30_luci-theme-bootstrap
sed -i 's/luci-theme-bootstrap/luci-theme-argon/g' ./feeds/luci/collections/luci/Makefile
sed -i 's/luci-theme-bootstrap/luci-theme-argon/g' feeds/luci/collections/luci-nginx/Makefile

# Material3主题
#git clone -b main https://github.com/KawaiiHachimi/luci-theme-material3.git package/diy/luci-theme-material3

# Maofan主题与首页络仪表盘
merge_package main https://github.com/huladabang/luci-theme-maofan.git package/diy/maofan packages
# 修改 Maofan 的 brand_title 为 OprX
MAOFAN_CFG="package/diy/maofan/packages/maofan-data/root/etc/config/maofan"
if [ -f "$MAOFAN_CFG" ]; then
    # 如果文件中已经有 option brand_title，则直接替换整行
    sed -i "s/^\s*option brand_title.*/	option brand_title 'OprX'/g" "$MAOFAN_CFG"
else
    echo "警告：未找到 $MAOFAN_CFG"
fi

#二）、翻墙系列（23.05编译系统自带为homeproxy）
#1、ssr-plus【需要sbwml的仓库，记得要更新golang的版本】
#rm -rf package/helloworld
#rm -rf feeds/luci/applications/luci-app-ssr-plus
#git clone https://github.com/fw876/helloworld.git package/helloworld

#采用kenzok8的small库
#git clone https://github.com/kenzok8/small.git package/helloworld

# sbwml的SSRP & Passwall
#rm -rf feeds/packages/net/{xray-core,v2ray-core,v2ray-geodata,sing-box}
#git clone https://github.com/sbwml/openwrt_helloworld package/helloworld -b v5

##FQ全部调到VPN菜单
#sed -i 's/services/vpn/g' package/helloworld/luci-app-ssr-plus/luasrc/controller/*.lua
#sed -i 's/services/vpn/g' package/helloworld/luci-app-ssr-plus/luasrc/model/cbi/shadowsocksr/*.lua
#sed -i 's/services/vpn/g' package/helloworld/luci-app-ssr-plus/luasrc/view/shadowsocksr/*.htm

#解决缺乏libopenssl-legacy依赖
#sed -i 's/ +libopenssl-legacy//g' package/helloworld/shadowsocksr-libev/Makefile

#2、passwall【需要sbwml的仓库，记得要更新golang的版本】
#克隆官方的，以及删除sbwml的
rm -rf package/new/helloworld
rm -rf feeds/luci/applications/luci-app-passwall
# 移除 openwrt feeds 自带的核心库
#rm -rf feeds/packages/net/{xray-core,v2ray-geodata,sing-box,chinadns-ng,dns2socks,hysteria,ipt2socks,microsocks,naiveproxy,shadowsocks-libev,shadowsocks-rust,shadowsocksr-libev,simple-obfs,tcping,trojan-plus,tuic-client,v2ray-plugin,xray-plugin,geoview,shadow-tls}
#git clone https://github.com/Openwrt-Passwall/openwrt-passwall-packages package/passwall-packages

# 移除 openwrt feeds 过时的luci版本
#rm -rf feeds/luci/applications/luci-app-passwall
#git clone https://github.com/Openwrt-Passwall/openwrt-passwall package/openwrt_helloworld

#采用kenzok8的small库
#git clone https://github.com/kenzok8/small.git package/openwrt_helloworld

# sbwml的SSRP & Passwall nikki
#rm -rf feeds/packages/net/{xray-core,v2ray-core,v2ray-geodata,sing-box}
#git clone https://github.com/sbwml/openwrt_helloworld package/openwrt_helloworld -b v5

#采用qiumos的库
rm -rf feeds/packages/net/{xray-core,v2ray-geodata,sing-box,chinadns-ng,dns2socks,hysteria,ipt2socks,microsocks,naiveproxy,shadowsocks-libev,shadowsocks-rust,shadowsocksr-libev,simple-obfs,tcping,trojan-plus,tuic-client,v2ray-plugin,xray-plugin,geoview,shadow-tls}
rm -rf feeds/luci/applications/luci-app-passwall
merge_package master https://github.com/QiuSimons/OpenWrt-Add.git package legacy/openwrt_helloworld

##FQ全部调到VPN菜单
sed -i 's/services/vpn/g' package/openwrt_helloworld/luci-app-passwall/luasrc/controller/*.lua
sed -i 's/services/vpn/g' package/openwrt_helloworld/luci-app-passwall/luasrc/passwall/*.lua
sed -i 's/services/vpn/g' package/openwrt_helloworld/luci-app-passwall/luasrc/model/cbi/passwall/client/*.lua
sed -i 's/services/vpn/g' package/openwrt_helloworld/luci-app-passwall/luasrc/model/cbi/passwall/server/*.lua
sed -i 's/services/vpn/g' package/openwrt_helloworld/luci-app-passwall/luasrc/view/passwall/app_update/*.htm
sed -i 's/services/vpn/g' package/openwrt_helloworld/luci-app-passwall/luasrc/view/passwall/socks_auto_switch/*.htm
sed -i 's/services/vpn/g' package/openwrt_helloworld/luci-app-passwall/luasrc/view/passwall/global/*.htm
sed -i 's/services/vpn/g' package/openwrt_helloworld/luci-app-passwall/luasrc/view/passwall/haproxy/*.htm
sed -i 's/services/vpn/g' package/openwrt_helloworld/luci-app-passwall/luasrc/view/passwall/log/*.htm
sed -i 's/services/vpn/g' package/openwrt_helloworld/luci-app-passwall/luasrc/view/passwall/node_list/*.htm
sed -i 's/services/vpn/g' package/openwrt_helloworld/luci-app-passwall/luasrc/view/passwall/rule/*.htm
sed -i 's/services/vpn/g' package/openwrt_helloworld/luci-app-passwall/luasrc/view/passwall/server/*.htm
# Passwall 白名单
echo '
teamviewer.com
epicgames.com
dangdang.com
account.synology.com
ddns.synology.com
checkip.synology.com
checkip.dyndns.org
checkipv6.synology.com
ntp.aliyun.com
cn.ntp.org.cn
ntp.ntsc.ac.cn
' >>./package/openwrt_helloworld/luci-app-passwall/root/usr/share/passwall/rules/direct_host

#3、clash
#1）openclash
rm -rf feeds/luci/applications/luci-app-openclash
rm -rf package/new/OpenClash
rm -rf package/openwrt_helloworld/luci-app-openclash
#sed -i '$a src-git openclash https://github.com/vernesong/OpenClash.git' feeds.conf.default
#注意master对应core打分master的分支，dev对应core的dev，
#git clone -b master --single-branch https://github.com/vernesong/OpenClash.git  package/diy/openclash
# 添加内核（新版只支持meta内核）
#wget https://github.com/vernesong/OpenClash/raw/core/master/meta/clash-linux-amd64-v1.tar.gz&&tar -zxvf *.tar.gz
#chmod 0755 clash
#rm -rf *.tar.gz&&mkdir -p package/base-files/files/etc/openclash/core&&mv clash package/base-files/files/etc/openclash/core/clash_meta
#chmod +x package/base-files/files/etc/openclash/core/clash*
##FQ全部调到VPN菜单
#sed -i 's/services/vpn/g' package/diy/openclash/luci-app-openclash/luasrc/controller/*.lua
#sed -i 's/services/vpn/g' package/diy/openclash/luci-app-openclash/luasrc/*.lua
#sed -i 's/services/vpn/g' package/diy/openclash/luci-app-openclash/luasrc/model/cbi/openclash/*.lua
#sed -i 's/services/vpn/g' package/diy/openclash/luci-app-openclash/luasrc/view/openclash/*.htm

# DHDAXCW骷髅头的preset-clash-core.sh
#mkdir -p package/base-files/files/etc/openclash/core
#CLASH_DEV_URL="https://raw.githubusercontent.com/vernesong/OpenClash/core/master/dev/clash-linux-${1}.tar.gz"
#CLASH_TUN_URL=$(curl -fsSL https://api.github.com/repos/vernesong/OpenClash/contents/master/premium\?ref\=core | grep download_url | grep $1 | awk -F '"' '{print $4}' | grep -v "v3" )
#CLASH_META_URL="https://raw.githubusercontent.com/vernesong/OpenClash/core/master/meta/clash-linux-${1}.tar.gz"
GEOIP_URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat"
GEOSITE_URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"
#wget -qO- $CLASH_DEV_URL | tar xOvz > package/base-files/files/etc/openclash/core/clash
#wget -qO- $CLASH_TUN_URL | gunzip -c > package/base-files/files/etc/openclash/core/clash_tun
#wget -qO- $CLASH_META_URL | tar xOvz > package/base-files/files/etc/openclash/core/clash_meta
#wget -qO- $GEOIP_URL > package/base-files/files/etc/openclash/GeoIP.dat
#wget -qO- $GEOSITE_URL > package/base-files/files/etc/openclash/GeoSite.dat
#chmod +x package/base-files/files/etc/openclash/core/clash*

# 4、mihomo（只支持firewall4.lede无望）
rm -rf package/openwrt_helloworld/luci-app-nikki
rm -rf package/openwrt_helloworld/nikki
#git clone --depth=1 https://github.com/nikkinikki-org/OpenWrt-nikki package/diy/OpenWrt-nikki
#sed -i 's/services/vpn/g' package/diy/OpenWrt-nikki/luci-app-nikki/root/usr/share/luci/menu.d/luci-app-nikki.json

# 5、homeproxy
rm -rf package/openwrt_helloworld/luci-app-homeproxy
rm -rf ./feeds/packages/net/sing-box
#git clone --depth=1 https://github.com/immortalwrt/homeproxy.git package/diy/luci-app-homeproxy
#merge_package v5 https://github.com/sbwml/openwrt_helloworld.git package/new chinadns-ng
#merge_package v5 https://github.com/sbwml/openwrt_helloworld.git package/new sing-box

#采用VIKINGYFY的【推荐】
#merge_package main https://github.com/VIKINGYFY/packages.git package/diy luci-app-homeproxy sing-box
#移动到VPN栏目
#sed -i 's/services/vpn/g' package/diy/luci-app-homeproxy/root/usr/share/luci/menu.d/luci-app-homeproxy.json

# 6、clashoo 【mihomo + sing-box】
git clone https://github.com/kenzok8/openwrt-clashoo.git  package/diy/openwrt-clashoo
# 2. 修改菜单归类（services -> vpn）
sed -i 's/services/vpn/g' package/diy/openwrt-clashoo/luci-app-clashoo/root/usr/share/luci/menu.d/luci-app-clashoo.json

# 预置 Clashoo 配置目录与 YAML 文件 (基于 upload 目录逻辑)
# 1. 创建固件内正确的目标目录 (存放于 /usr/share/clashoo/config/upload/)
mkdir -p files/usr/share/clashoo/config/upload

# 2. 直接下载 YAML 模板到 upload 目录，保持原文件名以便在界面中显示并切换
echo "下载 Clash_Mini.yaml ..."
curl -sSL -f -m 60 --retry 3 "https://raw.githubusercontent.com/Rabbit-Spec/Clash/Master/Yaml/Clash_Mini.yaml" \
  -o files/usr/share/clashoo/config/upload/01_Clash_Mini.yaml || echo "警告: Clash_Mini.yaml 下载失败"
  
echo "下载 Clash_Max.yaml ..."
curl -sSL -f -m 60 --retry 3 "https://raw.githubusercontent.com/Rabbit-Spec/Clash/Master/Yaml/Clash_Max.yaml" \
  -o files/usr/share/clashoo/config/upload/02_Clash_Max.yaml || echo "警告: Clash_Max.yaml 下载失败"
  
echo "下载 Clash_Duo.yaml ..."
curl -sSL -f -m 60 --retry 3 "https://raw.githubusercontent.com/Rabbit-Spec/Clash/Master/Yaml/Clash_Duo.yaml" \
  -o files/usr/share/clashoo/config/upload/03_Clash_Duo.yaml || echo "警告: Clash_Duo.yaml 下载失败"

echo "下载 baiye-single.yaml ..."
curl -sSL -f -m 60 --retry 3 "https://raw.githubusercontent.com/baiye1997/baiye-mihomo-rules/main/config/baiye-single.yaml" \
  -o files/usr/share/clashoo/config/upload/04_baiye-single.yaml || echo "警告: baiye-single.yaml 下载失败"
  
echo "下载 baiye-multiple.yaml ..."
curl -sSL -f -m 60 --retry 3 "https://raw.githubusercontent.com/baiye1997/baiye-mihomo-rules/main/config/baiye-multiple.yaml" \
  -o files/usr/share/clashoo/config/upload/05_baiye-multiple.yaml || echo "警告: baiye-multiple.yaml 下载失败"
  
# 3、修改 po 文件提示语
# 先修改被别的翻译成了的Subscription URL
JS_FILE="package/diy/openwrt-clashoo/luci-app-clashoo/htdocs/luci-static/resources/view/clashoo/config.js"
NEW_KEY="Subscription Link"
sed -i "s|_(\"Subscription URL\")|_(\"$NEW_KEY\")|g" "$JS_FILE" #【订阅链接】 只改这个标题
#sed -i "s|_('Subscription URL')|_('$NEW_KEY')|g" "$JS_FILE"   #【覆写设置】  这个不改
# 再修改po文件
PO_FILE="package/diy/openwrt-clashoo/luci-app-clashoo/po/zh-cn/clashoo.po"
if [ -f "$PO_FILE" ]; then
    echo "正在修改 PO 文件提示语..."
    # 模糊匹配整行，直接替换，完美避开特殊符号和空格带来的不匹配问题
	sed -i 's|^msgid "Subscription URL"$|msgid "Subscription Link"|' "$PO_FILE"
	sed -i 's|^msgstr "订阅链接"|msgstr "订阅链接（如用下面内置的配置文件01-05，请留空，只改配置文件里面的订阅URL。）"|' "$PO_FILE"
	sed -i 's|^msgstr "其他配置文件.*"|msgstr "使用内置配置文件（①编辑：添加订阅地址，②切换，③启动服务，④更新面板）"|' "$PO_FILE"
fi

# 7、daeuniverse 【honk + dae】
# 1. 克隆源码
git clone https://github.com/QiuSimons/luci-app-daeuniverse.git package/diy/daeuniverse
# 2. 修改菜单归类（services -> vpn）
sed -i 's/services/vpn/g' package/diy/daeuniverse/luci-app-daeuniverse/root/usr/share/luci/menu.d/luci-app-daeuniverse.json
# 3. 修改 Makefile，让 dae 默认不编译，仅默认编译 honk
# 将 DAEU_WITH_DAE 菜单下的 default y 改为 default n
sed -i '/config DAEU_WITH_DAE/,/endef/ s/default y/default n/' package/diy/daeuniverse/luci-app-daeuniverse/Makefile
# 4. 覆盖honk默认的 config.dae 配置 ★
cat << 'EOF' > package/diy/daeuniverse/luci-app-daeuniverse/root/etc/daeuniverse/honk/config.dae
# /etc/daeuniverse/honk/config.dae
# Load all honk files placed in ./config.d/.
include {
    config.d/*.dae
}

global {
    log_level: warn
    check_interval: 300s
    check_tolerance: 30ms
    lan_interface: br-lan
    wan_interface: auto
    auto_config_kernel_parameter: true
    disable_waiting_network: false
    data_dir: '/etc/daeuniverse/honk'
    log_file: '/var/log/daeuniverse/daeuniverse.log'
    store_subscribe: true
    dial_mode: domain
    bootstrap_resolver: '223.5.5.5:53'
    tcp_check_url: 'https://cp.cloudflare.com/generate_204'
    tcp_check_http_method: HEAD
    udp_check_dns: '223.5.5.5:53', '119.29.29.29:53'
}

assets {
    geodata {
        geosite: 'https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/release/geosite.dat'
        geoip: 'https://raw.githubusercontent.com/QiuSimons/geoip-moedove/refs/heads/main/geoip.dat'
    }
}
EOF

# 覆盖原有的 dns.dae，修复上游连接问题，保留防污染逻辑
cat << 'EOF' > package/diy/daeuniverse/luci-app-daeuniverse/root/etc/daeuniverse/honk/config.d/dns.dae
# dns.honk
dns {
    # bind: 'tcp+udp://[::]:53530'
    client_subnet: auto
    max_cache_size: 50000
    # ipversion_prefer: 4

    upstream {
        # 1. 本地直连 DoH（主力）
        local: 'https://dns.alidns.com/dns-query' -> direct
        
        # 2. 远程代理 DoH（用于获取无污染的海外IP）
        remote: 'https://dns.google/dns-query' -> proxy
        
        # 3. 兜底：可直连的备用DoH
        # 即使 proxy 全部失效，它也能保证基础解析不中断
        backup: 'https://1.1.1.1/dns-query' -> direct
    }

    routing {
        request {
            # 1. 本地域名、私有域名优先走 local，避免不必要的代理消耗
            qname(geosite:private) -> local
            qname(geosite:cn) -> local

            # 2. GFW 域名走代理查询
            qname(geosite:gfw) -> remote

            # 3. 默认兜底：未知域名先走 local
            fallback: local
        }

        response {
            # 1. 来自 remote 的结果，直接信任（它本身就是无污染的）
            upstream(remote) -> accept
            
            # 2. 如果走 backup 查到了结果，也先接受，保证可用性
            upstream(backup) -> accept

            # 3. 本地解析结果是国内 IP，直接接受（快速路径）
            ip(geoip:cn) -> accept
            
            # 4. 如果 local 的结果是非 CN IP，说明可能被污染，
            #    此时才去用 remote 重新查询，而不是无脑走 remote
            fallback: remote
        }
    }
}
EOF

# 7、单独的honk
#git clone https://github.com/szwjp/luci-app-honk.git package/diy/honk-openwrt
# 修改菜单归类（services -> vpn）
#sed -i 's/services/vpn/g' package/diy/honk-openwrt/luci-app-honk/root/usr/share/luci/menu.d/luci-app-honk.json
# 修改默认路由兜底：将 fallback: direct 改为 fallback: proxy
#sed -i 's/fallback: direct/fallback: proxy/g' package/diy/honk-openwrt/honk/files/config.dae
# 【修复】去除 Doona 下载 URL 重复拼接的文件名
#sed -i 's#URL:=$(DOONA_SOURCE_URL)/$(DOONA_ARCHIVE)#URL:=$(DOONA_SOURCE_URL)#' package/diy/honk-openwrt/honk/Makefile
# 【修复2】将默认的 SKIP 改为 OpenWrt 认可的 skip，跳过 hash 校验
#sed -i 's/?=SKIP/?=skip/g' package/diy/honk-openwrt/honk/Makefile
# 【修复3】将 honk-core 的下载标签从 staging 改为 source-47758678884
#sed -i 's#releases/download/staging/#releases/download/source-47758678884/#' package/diy/honk-openwrt/honk/Makefile

#三）、istore应用商店
rm -rf package/new/istore
git clone https://github.com/linkease/istore.git  package/diy/istore
git clone https://github.com/linkease/istore-ui.git package/diy/istore-ui
cd package/diy/istore
patch -p1 < ../../../diydata/data/patches/istore-lang.patch
cd -

#git clone https://github.com/ilxp/istore.git package/diy/istore   #修复了istore默认显示为中文

#四）、sirpdboy大神的相关插件
#中文netdata
rm -rf feeds/luci/applications/luci-app-netdata
git clone https://github.com/sirpdboy/luci-app-netdata.git package/diy/luci-app-netdata

#网络设置向导
git clone https://github.com/sirpdboy/luci-app-netwizard.git package/diy/netwizard
#git clone https://github.com/ilxp/luci-app-netwizard.git package/diy/netwizard
sed -i 's/Netwizard/设置向导/g' package/diy/netwizard/luci-app-netwizard/root/usr/share/luci/menu.d/luci-app-netwizard.json
#sed -i 's/eth1/eth0/g' package/diy/netwizard/luci-app-netwizard/root/etc/init.d/netwizard

#网络速度测试
git clone https://github.com/sirpdboy/netspeedtest.git package/diy/netspeedtest
sed -i 's/NetSpeedtest/网络测速/g' package/diy/netspeedtest/luci-app-netspeedtest/root/usr/share/luci/menu.d/luci-app-netspeedtest.json

#任务设置（会产生一个control管控栏目）
rm -rf package/sirpdboy/luci-app-taskplan
git clone https://github.com/sirpdboy/luci-app-taskplan package/diy/taskplan

#关机  编译不成功采用esir的
#git clone https://github.com/sirpdboy/luci-app-poweroffdevice package/diy/luci-app-poweroffdevice
#关机 poweroff（esir大神）
git clone https://github.com/esirplayground/luci-app-poweroff package/diy/luci-app-poweroff
sed -i 's/PowerOff/关机/g' package/diy/luci-app-poweroff/luasrc/controller/poweroff.lua

#家长控制（会生成Control管控栏目） #无法运行
#git clone https://github.com/sirpdboy/luci-app-parentcontrol package/diy/luci-app-parentcontrol
#sed -i 's/Parent Control/家长控制/g' package/diy/luci-app-parentcontrol/luasrc/controller/parentcontrol.lua
#sed -i 's/Control/管控/g' package/diy/luci-app-parentcontrol/luasrc/controller/parentcontrol.lua

#自动扩容分区
git clone https://github.com/sirpdboy/luci-app-partexp package/diy/partexp
sed -i 's/Partition Expansion/分区扩容/g' package/diy/partexp/luci-app-partexp/root/usr/share/luci/menu.d/luci-app-partexp.json

#ddns-go
rm -rf feeds/packages/net/ddns-go
rm -rf feeds/luci/applications/luci-app-ddns-go
git clone https://github.com/sirpdboy/luci-app-ddns-go package/diy/luci-app-ddns-go

#luck
rm -rf feeds/packages/net/lucky
git clone https://github.com/gdy666/luci-app-lucky package/diy/op-lucky
#默认不开启
sed -i 's/enabled '1'/enabled '0'/g' package/diy/op-lucky/lucky/files/luckyuci
 
#git clone https://github.com/sirpdboy/luci-app-lucky package/diy/op-lucky

#高级设置
git clone https://github.com/sirpdboy/luci-app-advanced.git package/diy/luci-app-advanced
#rm -rf package/diy/luci-app-advanced/htdocs #不能删除


##五）QOS相关
#石像鬼qos采用我自己的，会有一个QOS栏目生成
git clone -b main https://github.com/ilxp/iqos-openwrt.git  package/diy/iqos-openwrt

#2）eqos，采用luci自带的即可。把eqos放在管控下。不在列入Qos目录下
#rm -rf feeds/luci/applications/luci-app-eqos #lean库里没有eqos
#sed -i 's/network/QOS/g' feeds/luci/applications/luci-app-eqos/luasrc/controller/eqos.lua #将其移动到QOS或者control管控下
#git clone https://github.com/ilxp/luci-app-eqos.git  package/diy/luci-app-eqos  #我的会产生一个QOS栏目
#sed -i 's/network/control/g' package/diy/luci-app-eqos/luasrc/controller/eqos.lua
#sed -i 's/EQoS/网速控制/g' package/diy/luci-app-eqos/luasrc/controller/eqos.lua
git clone https://github.com/sirpdboy/luci-app-eqosplus  package/diy/luci-app-eqosplus

#nft-qos
rm -rf feeds/packages/net/nft-qos
rm -rf feeds/luci/applications/luci-app-nft-qos
git clone https://github.com/ilxp/openwrt-nft-qos.git  package/diy/openwrt-nft-qos
#merge_package master https://github.com/ilxp/openwrt-nft-qos.gi package/new luci-app-nft-qos nft-qos
#sed -i 's/services/qos/g' feeds/luci/applications/luci-app-nft-qos/luasrc/controller/nft-qos.lua   #将其移动到QOS目录下

#3)SQM
#sed -i 's/network/qos/g' feeds/luci/applications/luci-app-sqm/luasrc/controller/sqm.lua #将其移动到QOS下,2122系列此法不行
#把sqm放在qos栏目下（/network 改为/QOS）
#sed -i 's/\/network/\/qos/g' feeds/luci/applications/luci-app-sqm/root/usr/share/luci/menu.d/luci-app-sqm.json #没有nft-qos产生的QOS栏目。
# SQM Translation
mkdir -p feeds/packages/net/sqm-scripts/patches
#curl -s https://init2.cooluc.com/openwrt/patch/sqm/001-help-translation.patch > feeds/packages/net/sqm-scripts/patches/001-help-translation.patch
cp -f ./diydata/data/sqm/001-help-translation.patch  feeds/packages/net/sqm-scripts/patches/001-help-translation.patch

#qosmate
git clone https://github.com/hudra0/luci-app-qosmate package/diy/luci-app-qosmate
git clone https://github.com/hudra0/qosmate package/diy/qosmate
#修改wan口eth0
sed -i 's/eth1/eth0/g' package/diy/qosmate/etc/config/qosmate
#载入规则
#mkdir -p package/base-files/files/etc/qosmate.d
#cp -f ./diydata/data/qosmate.d/inline_dscptag.nft package/base-files/files/etc/qosmate.d/inline_dscptag.nft
#移动到qos栏目
sed -i 's/\/network/\/qos/g' package/diy/luci-app-qosmate/root/usr/share/luci/menu.d/luci-app-qosmate.json

#六）、DNS相关（openwrt带mosdns）
#1）smartdns（lede是lede的luci18-branch，master分支是js，lede的luci-23.05分支是js）
#rm -rf feeds/packages/net/smartdns
#rm -rf feeds/luci/applications/luci-app-smartdns
#git clone -b master https://github.com/pymumu/luci-app-smartdns.git package/diy/luci-app-smartdns  #官方的smartdns安装不上，只用luci库里的
#git clone https://github.com/pymumu/openwrt-smartdns.git package/diy/smartdns

mkdir -p package/base-files/files/etc/smartdns
#中国域名列表
#下载三个最新列表合并到cn.conf
wget -qO- "https://cdn.jsdelivr.net/gh/Loyalsoldier/v2ray-rules-dat@release/direct-list.txt"  >> package/base-files/files/etc/smartdns/cn.conf
wget -qO- "https://cdn.jsdelivr.net/gh/Loyalsoldier/v2ray-rules-datt@release/apple-cn.txt"    >> package/base-files/files/etc/smartdns/cn.conf
wget -qO- "https://cdn.jsdelivr.net/gh/Loyalsoldier/v2ray-rules-dat@release/google-cn.txt"   >> package/base-files/files/etc/smartdns/cn.conf
#去除full regexp并指定china组解析
sed "s/^full://g;s/^regexp:.*$//g;s/^/nameserver \//g;s/$/\/cn/g" -i package/base-files/files/etc/smartdns/cn.conf
chmod +x package/base-files/files/etc/smartdns/cn.conf

#广告域名列表
wget -qO- "https://cdn.jsdelivr.net/gh/Loyalsoldier/v2ray-rules-dat@release/reject-list.txt"  >> package/base-files/files/etc/smartdns/block.conf
wget -qO- "https://cdn.jsdelivr.net/gh/Loyalsoldier/v2ray-rules-dat@release/win-spy.txt"  >> package/base-files/files/etc/smartdns/block.conf
wget -qO- "https://cdn.jsdelivr.net/gh/Loyalsoldier/v2ray-rules-dat@release/win-extra.txt"  >> package/base-files/files/etc/smartdns/block.conf
sed "s/^full://g;s/^regexp:.*$//g;s/^/address \//g;s/$/\/#/g" -i package/base-files/files/etc/smartdns/block.conf
chmod +x package/base-files/files/etc/smartdns/block.conf

#2）mosdns
rm -rf feeds/packages/net/mosdns
rm -rf feeds/luci/applications/luci-app-mosdns
rm -rf feeds/packages/net/v2ray-geodata
git clone -b v5 --single-branch https://github.com/sbwml/luci-app-mosdns package/diy/luci-app-mosdns
git clone https://github.com/sbwml/v2ray-geodata package/v2ray-geodata
#修改geoip-only-cn-private.dat为全部数据
sed -i 's/geoip-only-cn-private.dat/geoip.dat/g' package/v2ray-geodata/Makefile   
#git clone -b master --single-branch https://github.com/QiuSimons/openwrt-mos  package/diy/openwrt-mos

#七、广告过滤
#1）adguardhome带核心安装。
#rm -rf feeds/packages/net/adguardhome
rm -rf feeds/luci/applications/luci-app-adguardhome
rm -rf package/new/luci-app-adguardhome
#可以选择版本的luci-app-adguardhome
#merge_package master https://github.com/Hyy2001X/AutoBuild-Packages.git package/new luci-app-adguardhome

#merge_package master https://github.com/immortalwrt/luci.git  package/new  applications/luci-app-adguardhome
#sed -i 's/+adguardhome/ /g' package/new/luci-app-adguardhome/Makefile

#kiddin9的luci-app-adguardhome
#merge_package main https://github.com/kiddin9/kwrt-packages.gitt package/new adguardhome r8101 luci-app-openvpn-server
#sed -i 's/services/vpn/g' package/kiddin/luci-app-openvpn-server/luasrc/controller/openvpn-server.lua
#git clone -b master --single-branch https://github.com/kiddin9/openwrt-adguardhome package/diy/openwrt-adguardhome #编译不成功

#git clone https://github.com/kenzok78/luci-app-adguardhome.git package/new/luci-app-adguardhome  #不好用
#不需要二进制
#sed -i 's/+PACKAGE_$(PKG_NAME)_INCLUDE_binary:adguardhome/ /g' package/new/luci-app-adguardhome/Makefile
#sed -i '/PKG_CONFIG_DEPENDS:= CONFIG_PACKAGE_$(PKG_NAME)_INCLUDE_binary/d' package/new/luci-app-adguardhome/Makefile

# 添加内核
#v0.107.X内核
#latest_version="$(curl -s https://github.com/AdguardTeam/AdGuardHome/tags | grep -Eo "v[0-9\.]+\-*r*c*[0-9]*.tar.gz" | sed -n '/[0-9][0-9]/p' | sed -n 1p | sed 's/.tar.gz//g')"
#v0.108.X内核，api里面没有v0.107.
#latest_version="$(curl -s https://api.github.com/repos/AdguardTeam/AdGuardHome/tags | grep -Eo "v0.108.0-b.+[0-9\.]" | head -n 1)"

#解压缩
#wget https://github.com/AdguardTeam/AdGuardHome/releases/download/${latest_version}/AdGuardHome_linux_amd64.tar.gz&&tar -zxvf *.tar.gz
#chmod 0755 AdGuardHome
#chmod 0755 AdGuardHome/AdGuardHome
#rm -rf *.tar.gz&&mkdir -p package/base-files/files/usr/bin&&mv AdGuardHome/AdGuardHome package/base-files/files/usr/bin/

#2）ikoolproxy与openssl
#由于openssl从1.1.1升级到了3.0.10导致ikoolproxy无法下载证书。故只能退回。https://github.com/coolsnowwolf/lede/commit/7494eb16185a176de226f55e842cadf94f1c5a11
#rm -rf package/libs/openssl
#rm -rf include/openssl-module.mk
#w版本
#git clone -b main --single-branch https://github.com/ilxp/opensslw.git  package/libs/openssl

#merge_package main https://github.com/ilxp/luci-app-ikoolproxy.git package/new luci-app-ikoolproxy
#git clone -b main --single-branch https://github.com/ilxp/luci-app-ikoolproxy.git package/diy/luci-app-ikoolproxy

git clone -b main --single-branch https://github.com/ilxp/admask-openwrt.git package/diy/admask-openwrt

#3）dnsfilter去广告广告kiddin9大神
#git clone --depth 1 https://github.com/kiddin9/luci-app-dnsfilter package/diy/luci-app-dnsfilter

#七、管控相关
#1） APP 过滤
git clone -b master --depth 1 https://github.com/destan19/OpenAppFilter.git package/diy/OpenAppFilter
#sed -i 's/services/control/g' package/diy/OpenAppFilter/luci-app-oaf/luasrc/controller/*.lua  #新版不能移动，否则没有数据

#git clone -b master --depth 1 https://github.com/sbwml/OpenAppFilter.git  package/diy/OpenAppFilter
#sed -i 's/services/control/g' package/diy/OpenAppFilter/luci-app-oaf/root/usr/share/luci/menu.d/luci-app-oaf.json

#更新特征库
pushd package/diy/OpenAppFilter
#wget -qO - https://github.com/QiuSimons/OpenAppFilter-destan19/commit/9088cc2.patch | patch -p1 #失败
#wget https://www.openappfilter.com/assets/feature/feature2.0_cn_23.07.29.cfg -O ./open-app-filter/files/feature.cfg
wget https://github.com/ilxp/oaf/raw/main/feature.cfg -O ./open-app-filter/files/feature.cfg
popd
#翻译应用过滤
#sed -i 's/Parental Control/行为管理/g' package/diy/OpenAppFilter/luci-app-oaf/luasrc/controller/oaf.lua

#2、管控
rm -rf feeds/luci/applications/luci-app-control-webrestriction
rm -rf feeds/luci/applications/luci-app-accesscontrol
rm -rf feeds/luci/applications/luci-app-control-timewol
rm -rf feeds/luci/applications//luci-app-wol
rm -rf feeds/luci/applications/luci-app-control-weburl
rm -rf feeds/luci/applications/luci-app-timecontrol
rm -rf feeds/luci/applications/luci-app-filebrowser
rm -rf package/new/custom/luci-app-wolplus

rm -rf feeds/luci/applications/luci-app-openvpn-server  #采用lienol的，会生成一个vpn的栏目
#merge_package main https://github.com/Lienol/openwrt-package.git package/new luci-app-openvpn-server
#git clone -b main https://github.com/szwjp/luci-app-openvpn-server package/diy/luci-app-openvpn-server #[这个会第一次启动3分钟耗时]
git clone -b main https://github.com/ilxp/luci-app-openvpn-server package/diy/luci-app-openvpn-server

#采用我自己的controlplus
git clone -b main https://github.com/ilxp/controlplus-openwrt  package/diy/controlplus-openwrt

#八、其他luci-app
#1、turboacc去dns
#rm -rf feeds/luci/applications/luci-app-turboacc
#merge_package master https://github.com/xiangfeidexiaohuo/openwrt-packages.git package/new patch/luci-app-turboacc

#适配 firewall4
#merge_package luci https://github.com/chenmozhijin/turboacc.git package/new/turboacc luci-app-turboacc
#修改 bbr为bbr3
#sed -i 's/kmod-tcp-bbr/kmod-tcp-bbr3/g' package/new/turboacc/luci-app-turboacc/Makefile

#适lede的luci23.05已经适配 firewall4，#lede的在oR上会导致没有其他系统软件，慎用
#merge_package openwrt-24.10 https://github.com/coolsnowwolf/luci.git package/new applications/luci-app-turboacc
#sed -i 's/kmod-ipt-offload/kmod-nft-offload /g' package/new/luci-app-turboacc/Makefile
#修改 bbr为bbr3
#sed -i 's/kmod-tcp-bbr/kmod-tcp-bbr3/g' package/new/luci-app-turboacc/Makefile

# 最新的acc
#git clone --depth 1 https://github.com/Arthur97172/luci-app-turboacc.git  package/new/luci-app-turboacc
#git clone --depth 1 https://github.com/AA9skillz-BN/luci-app-zwrt-turboacc.git  package/new/luci-app-zwrt-turboacc

#2、京东签到 By Jerrykuku 作者已关闭了
#git clone --depth 1 https://github.com/jerrykuku/node-request.git package/new/node-request
#git clone --depth 1 https://github.com/jerrykuku/luci-app-jd-dailybonus.git package/new/luci-app-jd-dailybonus

#3、网易云音乐解锁 js
rm -rf feeds/applications/luci-app-unblockmusic
rm -rf package/new/luci-app-unblockneteasemusic
git clone -b js https://github.com/UnblockNeteaseMusic/luci-app-unblockneteasemusic package/new/luci-app-unblockneteasemusic
sed -i 's/解除网易云音乐播放限制/网易云音乐解锁/g' package/new/luci-app-unblockneteasemusic/root/usr/share/luci/menu.d/luci-app-unblockneteasemusic.json
sed -i 's, +node,,g' package/new/luci-app-unblockneteasemusic/Makefile
pushd package/new/luci-app-unblockneteasemusic
    wget -qO - https://github.com/UnblockNeteaseMusic/luci-app-unblockneteasemusic/commit/a880428.patch | patch -p1
popd

#4、filebrowser文件浏览器
#rm -rf feeds/luci/applications/luci-app-filebrowser
# filebrowser 文件浏览器
#merge_package main https://github.com/Lienol/openwrt-package package/custom luci-app-filebrowser
#sed -i 's/File Browser/文件浏览器/g' package/diy/luci-app-filebrowser/luasrc/controller/filebrowser.lua

#5、流量监视
git clone -b master --depth 1 https://github.com/brvphoenix/wrtbwmon.git package/new/wrtbwmon
git clone -b master --depth 1 https://github.com/brvphoenix/luci-app-wrtbwmon.git package/new/luci-app-wrtbwmon

#6、zerotier #lede自带的已经是在vpn栏目
rm -Rf feeds/luci/applications/luci-app-zerotier
rm -Rf feeds/packages/net/zerotier  #lede的版本新
merge_package master https://github.com/coolsnowwolf/packages.git feeds/packages/net net/zerotier
rm -Rf package/new/custom/luci-app-zerotier
rm -Rf package/new/luci-app-zerotier
merge_package main https://github.com/sbwml/openwrt_pkgs.git package/new luci-app-zerotier
#移动搭配vpn栏目
sed -i 's/services/vpn/g' package/new/luci-app-zerotier/root/usr/share/luci/menu.d/luci-app-zerotier.json

#sed -i 's/services/vpn/g' package/new/custom/luci-app-zerotier/root/usr/share/luci/menu.d/luci-app-zerotier.json

#7、终端ZSH工具
# DHDAXCW骷髅头的preset-terminal-tools.sh
#mkdir -p files/root
#pushd files/root
## Install oh-my-zsh
# Clone oh-my-zsh repository
#git clone https://github.com/ohmyzsh/ohmyzsh ./.oh-my-zsh
# Install extra plugins
#git clone https://github.com/zsh-users/zsh-autosuggestions ./.oh-my-zsh/custom/plugins/zsh-autosuggestions
#git clone https://github.com/zsh-users/zsh-syntax-highlighting.git ./.oh-my-zsh/custom/plugins/zsh-syntax-highlighting
#git clone https://github.com/zsh-users/zsh-completions ./.oh-my-zsh/custom/plugins/zsh-completions
# Get .zshrc dotfile
#cp ../.././diydata/data/zsh/.zshrc .
#popd
# Change default shell to zsh将系统/bin/ash/改为/usr/bin/zsh
#sed -i 's/\/bin\/ash/\/usr\/bin\/zsh/g' package/base-files/files/etc/passwd 
#sed -i 's/\/bin\/bash/\/usr\/bin\/zsh/g' package/base-files/files/etc/passwd

#sbwml大神已经改成bash了。所以将bash改为zsh
#sed -i 's/\/bin\/bash/\/usr\/bin\/zsh/g' package/base-files/files/etc/passwd

#8、Docker 容器  js
# sbwml大神 【yaof使用sbwml的最新】
#rm -rf feeds/luci/applications/luci-app-dockerman
#git clone https://github.com/sbwml/luci-app-dockerman -b openwrt-25.12 feeds/luci/applications/luci-app-dockerman
#rm -rf feeds/packages/utils/{docker,dockerd,containerd,runc}
#git clone https://github.com/sbwml/packages_utils_docker feeds/packages/utils/docker
#git clone https://github.com/sbwml/packages_utils_dockerd feeds/packages/utils/dockerd
#git clone https://github.com/sbwml/packages_utils_containerd feeds/packages/utils/containerd
#git clone https://github.com/sbwml/packages_utils_runc feeds/packages/utils/runc

#采用nftables的podman替代docker 
git clone https://github.com/Zerogiven-OpenWRT-Packages/luci-app-podman  package/diy/luci-app-podman
rm -rf feeds/packages/lang/rust  #25.12为1.96.0 无法编译通过  采用sbwml的1.95.0
git clone https://github.com/sbwml/packages_lang_rust -b main feeds/packages/lang/rust

#9、全能推送（商店自己安装）
#rm -rf feeds/luci/applications/luci-app-pushbot
#git clone https://github.com/zzsj0928/luci-app-pushbot.git package/diy/luci-app-pushbot

#10、NIC driver - R8168 & R8125 & R8152 & R8101
rm -rf package/kernel/{r8168,r8101,r8125,r8126,r8127}
git clone https://$github/sbwml/package_kernel_r8168 package/kernel/r8168
git clone https://$github/sbwml/package_kernel_r8152 package/kernel/r8152
git clone https://$github/sbwml/package_kernel_r8101 package/kernel/r8101
git clone https://$github/sbwml/package_kernel_r8125 package/kernel/r8125
git clone https://$github/sbwml/package_kernel_r8126 package/kernel/r8126
git clone https://$github/sbwml/package_kernel_r8127 package/kernel/r8127

#11、openlist2
rm -rf feeds/luci/applications/luci-app-openlist
rm -rf feeds/packages/net/openlist
git clone https://github.com/sbwml/luci-app-openlist2 package/new/openlist2
#移动到nas栏目
sed -i 's/services/nas/g' package/new/openlist2/luci-app-openlist2/root/usr/share/luci/menu.d/luci-app-openlist2.json

#12、diskman
merge_package master https://github.com/lisaac/luci-app-diskman.git package/new applications/luci-app-diskman

#13、lan口设置  不能在workflow上打。（只能打成功lede的patch）（新版采用default-setting配置）
#rm -rf target/linux/x86/base-files/etc/board.d/02_network  #清除系统自带的02，需要lede的才能patche成功。
#wget -N https://raw.githubusercontent.com/coolsnowwolf/lede/master/target/linux/x86/base-files/etc/board.d/02_network -P target/linux/x86/base-files/etc/board.d/
#patch -p1 <./diydata/data/patches/def_set_interfaces_lan_wan.patch

#14、chatgpt
#git clone --depth=1 https://github.com/sirpdboy/luci-app-chatgpt-web package/luci-app-chatgpt

#15、在线升级（通过对链接的前缀10.16.2024进行比较大小进行升级）
 #原地址：https://github.com/ilxp/builder/releases/download/标签名/10.16.2024-oprx-x86-64-generic-squashfs-combined-efi.img.gz
 #原地址：https://github.com/ilxp/builder/releases/download/标签名/vermd5.txt  其中firmware为固定的tag名称。在Release发布的时候注意。
git clone https://github.com/ilxp/openwrt-gpsysupgrade-kiddin9  package/diy/openwrt-gpsysupgrade
#改固件（要先改）
sed -i "s/oprx/oprx-oR/g" package/diy/openwrt-gpsysupgrade/luci-app-gpsysupgrade/luasrc/model/cbi/gpsysupgrade/sysupgrade.lua
#改仓库名builder
sed -i "s/builder/oprx-release/g" package/diy/openwrt-gpsysupgrade/luci-app-gpsysupgrade/luasrc/model/cbi/gpsysupgrade/sysupgrade.lua
#改vermd5名称：
sed -i "s/vermd5/vermd5-oR/g" package/diy/openwrt-gpsysupgrade/luci-app-gpsysupgrade/luasrc/model/cbi/gpsysupgrade/sysupgrade.lua
##全部调到系统菜单
sed -i 's/services/system/g' package/diy/openwrt-gpsysupgrade/luci-app-gpsysupgrade/luasrc/controller/*.lua
sed -i 's/services/system/g' package/diy/openwrt-gpsysupgrade/luci-app-gpsysupgrade/luasrc/view/admin_status/index/*.htm
sed -i 's/services/system/g' package/diy/openwrt-gpsysupgrade/luci-app-gpsysupgrade/luasrc/view/gpsysupgrade/*.htm

#2）ONUP
git clone -b main --single-branch https://github.com/ilxp/onup-openwrt.git  package/diy/onup-openwrt
#将版本号以及固件的相关信息写入默认配置文件。
#cat >> package/diy/onup-openwrt/onup/files/etc/onup/default <<EOF
#Author=ilxp
#Github=https://github.com/ilxp/oprx-release
#TARGET_PROFILE=x86_64
#TARGET_BOARD=x86
#TARGET_SUBTARGET=64
#TARGET_FLAG=${TARGET_FLAG}
#OP_VERSION=${OP_VERSION}
#OP_AUTHOR=openwrt  
#OP_REPO=openwrt-24.10
#OP_BRANCH=openwrt-24.10
#FW_Prefix="OprX"
#FW_Release_Tag="firmware"
#Mirror_List="https://ghfast.top,https://ghproxy.net,https://gh-proxy.org"
#Mirror_Random="1"
#Mirror_Retry="1"

#EOF


#修改内容:被改内容包含/时可用#或者|,包含/或者#时，只用用|，含|换回/或#,有引用变量时要用双引号。
#修改 json地址
sed -i 's#API_Url=.*#API_Url=https://github.com/ilxp/oprx-release/releases/download/firmware/oR.json#g' \
    package/diy/onup-openwrt/onup/files/etc/onup/default
#sed -i 's|API_Url=.*|API_Url=https://github.com/ilxp/oprx-release/releases/download/firmware/oP.json|g' package/diy/onup-openwrt/onup/files/etc/onup/default
#1）固件前缀和标签
sed -i 's/TARGET_FLAG=.*/TARGET_FLAG=oR/g' package/diy/onup-openwrt/onup/files/etc/onup/default
sed -i 's/FW_Prefix=.*/FW_Prefix=OprX/g' package/diy/onup-openwrt/onup/files/etc/onup/default
#2）版本号：需要固定成：R24.1.1-20240101
#build_date=$(date +%Y%m%d%H)  #日期+小时
#short_date=$(TZ=UTC-8 date +'%y.%m.%d' | awk -F. '{print $1"."$2+0"."$3+0}') #24年1月1日：24.1.1
short_date=$(TZ=UTC-8 date +'%y.%-m.%-d') #24年1月1日：24.1.1
build_date=$(TZ=UTC-8 date +'%Y%m%d%H')
#OP_VERSION="${short_date}-${build_date}"
OP_VERSION="${latest_release}-${build_date}"  #oR使用类似：25.12.5-2026.923
sed -i "s|OP_VERSION=.*|OP_VERSION=$OP_VERSION|g" package/diy/onup-openwrt/onup/files/etc/onup/default  #可用/#|,使用双引号
#3）源码作者
sed -i 's/OP_AUTHOR=.*/OP_AUTHOR=openwrt/g' package/diy/onup-openwrt/onup/files/etc/onup/default
#4）项目
sed -i 's/OP_REPO=.*/OP_REPO=openwrt/g' package/diy/onup-openwrt/onup/files/etc/onup/default
#5）分支
sed -i 's/OP_BRANCH=.*/OP_BRANCH=25.12/g' package/diy/onup-openwrt/onup/files/etc/onup/default

#17、更换 Nodejs 版本
rm -rf feeds/packages/lang/node
git clone https://github.com/sbwml/feeds_packages_lang_node-prebuilt -b packages-25.12 feeds/packages/lang/node
#rm -rf ./feeds/packages/lang/node
#merge_package master https://github.com/QiuSimons/OpenWrt-Add  package/custom  feeds_packages_lang_node-prebuilt
#cp -rf ../package/custom/feeds_packages_lang_node-prebuilt ./feeds/packages/lang/node

#18、相关引擎
# Shortcut Forwarding Engine
#git clone https://git.cooluc.com/sbwml/shortcut-fe package/new/shortcut-fe
# FullCone module
#git clone https://git.cooluc.com/sbwml/nft-fullcone package/new/nft-fullcone  #使用 flowcone
# IPv6 NAT
#git clone https://github.com/sbwml/packages_new_nat6 package/new/nat6
# natflow
#git clone https://github.com/sbwml/package_new_natflow package/new/natflow

#git clone https://github.com/QiuSimons/openwrt-natflow package/new/natflow

#19、sbwml大神的优

# TTYD
sed -i 's/services/system/g' feeds/luci/applications/luci-app-ttyd/root/usr/share/luci/menu.d/luci-app-ttyd.json
sed -i '3 a\\t\t"order": 50,' feeds/luci/applications/luci-app-ttyd/root/usr/share/luci/menu.d/luci-app-ttyd.json
sed -i 's/procd_set_param stdout 1/procd_set_param stdout 0/g' feeds/packages/utils/ttyd/files/ttyd.init
sed -i 's/procd_set_param stderr 1/procd_set_param stderr 0/g' feeds/packages/utils/ttyd/files/ttyd.init
#强制删除 -i 绑定网卡的参数
#sed -i 's/${interface:+-i $interface} \\//g' feeds/packages/utils/ttyd/files/ttyd.init

#20、autocore
rm -rf package/system/autocore 
##git clone -b openwrt-25.12 --depth 1 https://github.com/sbwml/autocore-arm  package/system/autocore
git clone https://github.com/sbwml/autocore-arm  package/system/autocore
#sed -i '/init/d' package/system/autocore/Makefile
#sed -i '/autocore.json/a\\	$(INSTALL_BIN) ./files/x86/autocore $(1)/etc/init.d/' package/system/autocore/Makefile
#sed -i '/autocore.json/a\\	$(INSTALL_DIR) $(1)/etc/init.d' package/system/autocore/Makefile
#cp -rf ./diydata/data/autocore  package/system/autocore/files/x86/  ##sbwml的cpu使用率有问题。采用yaof的
#sed -i 's/png/svg/g' package/system/autocore/files/generic/29_ports.js

#直接采用QiuSimons修改好的sbwml的 【已经不存在了】
#merge_package master https://github.com/QiuSimons/OpenWrt-Add.git  package/system/autocore apps/autocore-arm

#采用immortalwrt的
# AutoCore
#merge_package openwrt-23.05 https://github.com/immortalwrt/immortalwrt.git package/new package/emortal/autocore
#sed -i 's/"getTempInfo" /"getTempInfo", "getCPUBench", "getCPUUsage" /g' package/new/autocore/files/luci-mod-status-autocore.json
#rm -rf ./package/new/autocore/files/autocore
#wget https://raw.githubusercontent.com/QiuSimons/OpenWrt-Add/master/autocore -O package/new/autocore/files/autocore
#sed -i '/i386 i686 x86_64/{n;n;n;d;}' package/new/autocore/Makefile
#sed -i '/i386 i686 x86_64/d' package/new/autocore/Makefile
#rm -rf ./feeds/luci/modules/luci-base
#merge_package openwrt-23.05 https://github.com/immortalwrt/luci.git feeds/luci/modules modules/luci-base
#sed -i "s,(br-lan),,g" feeds/luci/modules/luci-base/root/usr/share/rpcd/ucode/luci
#rm -rf ./feeds/luci/modules/luci-mod-status
#merge_package openwrt-23.05 https://github.com/immortalwrt/luci.git feeds/luci/modules modules/luci-mod-status
#rm -rf ./feeds/packages/utils/coremark
#merge_package master https://github.com/immortalwrt/packages.git feeds/packages/utils utils/coremark
#sed -i "s,-O3,-Ofast -funroll-loops -fpeel-loops -fgcse-sm -fgcse-las,g" feeds/packages/utils/coremark/Makefile
#merge_package openwrt-23.05 https://github.com/immortalwrt/immortalwrt.git package/utils package/utils/mhz

#17、samba4-luci
rm -rf feeds/luci/applications/luci-app-samba4
merge_package master https://github.com/openwrt/luci.git feeds/luci/applications applications/luci-app-samba4

# 17、移动栏目
sed -i 's/services/nas/g' feeds/luci/applications/luci-app-hd-idle/root/usr/share/luci/menu.d/luci-app-hd-idle.json
sed -i 's/services/nas/g' feeds/luci/applications/luci-app-samba4/root/usr/share/luci/menu.d/luci-app-samba4.json
#for ledede luci18.06
#sed -i 's/services/nas/g' feeds/luci/applications/luci-app-samba4/luasrc/controller/samba4.lua

#21、 samba4 - bump version
rm -rf feeds/packages/net/samba4
git clone https://github.com/sbwml/feeds_packages_net_samba4 feeds/packages/net/samba4
# liburing - 2.7 (samba-4.21.0)
rm -rf feeds/packages/libs/liburing
git clone https://github.com/sbwml/feeds_packages_libs_liburing feeds/packages/libs/liburing
# enable multi-channel
sed -i '/workgroup/a \\n\t## enable multi-channel' feeds/packages/net/samba4/files/smb.conf.template
sed -i '/enable multi-channel/a \\tserver multi channel support = yes' feeds/packages/net/samba4/files/smb.conf.template
# default config
sed -i 's/#aio read size = 0/aio read size = 0/g' feeds/packages/net/samba4/files/smb.conf.template
sed -i 's/#aio write size = 0/aio write size = 0/g' feeds/packages/net/samba4/files/smb.conf.template
sed -i 's/invalid users = root/#invalid users = root/g' feeds/packages/net/samba4/files/smb.conf.template
sed -i 's/bind interfaces only = yes/bind interfaces only = no/g' feeds/packages/net/samba4/files/smb.conf.template
sed -i 's/#create mask/create mask/g' feeds/packages/net/samba4/files/smb.conf.template
sed -i 's/#directory mask/directory mask/g' feeds/packages/net/samba4/files/smb.conf.template
sed -i 's/0666/0644/g;s/0744/0755/g;s/0777/0755/g' feeds/luci/applications/luci-app-samba4/htdocs/luci-static/resources/view/samba4.js
sed -i 's/0666/0644/g;s/0777/0755/g' feeds/packages/net/samba4/files/samba.config
sed -i 's/0666/0644/g;s/0777/0755/g' feeds/packages/net/samba4/files/smb.conf.template

#22、USB 打印机与KMS 激活助手  #USB 打印机 会产生一个nas项目
merge_package master https://github.com/QiuSimons/OpenWrt-Add.git package/new legacy/openwrt_pkgs/luci-app-usb-printer

#23、KMS 激活助手
merge_package master https://github.com/QiuSimons/OpenWrt-Add.git package/new  legacy/openwrt_pkgs/luci-app-vlmcsd
merge_package master https://github.com/QiuSimons/OpenWrt-Add.git package/new  legacy/openwrt_pkgs/vlmcsd

#24、 清理内存
merge_package master https://github.com/QiuSimons/OpenWrt-Add.git package/new apps/luci-app-ramfree

#25、 OLED 驱动程序
git clone -b master --depth 1 https://github.com/NateLol/luci-app-oled.git package/new/luci-app-oled

#26、 natmap 系统自带
#git clone --depth 1 https://github.com/muink/luci-app-natmapt  package/new/luci-app-natmapt
#git clone --depth 1 https://github.com/muink/openwrt-natmapt  package/new/openwrt-natmapt 

# 22、UPX 可执行软件压缩  来源sbwml的00-prepare_base.sh
#sed -i '/patchelf pkgconf/i\tools-y += ucl upx' ./tools/Makefile
#sed -i '\/autoconf\/compile :=/i\$(curdir)/upx/compile := $(curdir)/ucl/compile' ./tools/Makefile
#merge_package main https://github.com/ilxp/upx-openwrt.git tools upx   #最新版5.2.1

patch -p1 <./diydata/data/patches/upx/0001-tools-add-upx-tools.patch
patch -p1 <./diydata/data/patches/upx/0002-rootfs-add-upx-compression-support.patch
#将需要压缩的upx_list.txt 【已经build-oprx中处理】
#curl -s https://raw.githubusercontent.com/sbwml/r4s_build_script/master/openwrt/generic/upx_list.txt -o upx_list.txt

#23 v2raya
git clone --depth 1 https://github.com/zxlhhyccc/luci-app-v2raya.git package/new/luci-app-v2raya
rm -rf ./feeds/packages/net/v2raya
merge_package master https://github.com/openwrt/packages.git package/new net/v2raya

#sbwml的Upnp 移动以及翻译
sed -i "s/network/services/g" feeds/luci/applications/luci-app-upnp/root/usr/share/luci/menu.d/luci-app-upnp.json
# 精简 UPnP 菜单名称
#sed -i 's#\"title\": \"UPnP IGD \& PCP/NAT-PMP\"#\"title\": \"UPnP\"#g' feeds/luci/applications/luci-app-upnp/root/usr/share/luci/menu.d/luci-app-upnp.json

#24、bandix 网络流量监控应
git clone https://github.com/timsaya/luci-app-bandix-plus  package/new/bandix-luci
git clone https://github.com/timsaya/openwrt-bandix-plus  package/new/bandix

#fullconenat-nft
#rm -rf package/new/nft-fullcone
#merge_package master https://github.com/QiuSimons/OpenWrt-Add.git package/new lede_pkg/fullconenat-nft

#fanchmwrt
#git clone https://github.com/fanchmwrt/fanchmwrt-packages.git package/fcm-packages
#merge_package fanchmwrt-25.12.2 https://github.com/fanchmwrt/fanchmwrt.git package package/fcm
#fcmwrt的oaf更新特征库
#pushd package/fcm
#wget https://github.com/ilxp/oaf/raw/main/feature.cfg -O ./fwxd/files/feature.cfg
#popd
#删除主题依赖
#sed -i "s/+luci-i18n-base-zh-cn/ /g" package/fcm/luci-theme-fanchmwrt/Makefile
#nf补丁
#rm -rf target/linux/generic/hack-6.12/950-fwx-nf-conn-struct-user-hook.patch
#wget -P target/linux/generic/hack-6.12/ https://github.com/fanchmwrt/fanchmwrt/raw/fanchmwrt-25.12.2/target/linux/generic/hack-6.12/950-fwx-nf-conn-struct-user-hook.patch

#FlowCone 
merge_package master https://github.com/QiuSimons/FlowCone.git  package/new/FlowCone openwrt

##########################################################################


chmod -R 755 ./
find ./ -name *.orig | xargs rm -f
find ./ -name *.rej | xargs rm -f

exit 0