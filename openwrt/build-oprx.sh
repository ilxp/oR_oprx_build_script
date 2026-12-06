#!/bin/bash -e
export RED_COLOR='\e[1;31m'
export GREEN_COLOR='\e[1;32m'
export YELLOW_COLOR='\e[1;33m'
export BLUE_COLOR='\e[1;34m'
export PINK_COLOR='\e[1;35m'
export SHAN='\e[1;33;5m'
export RES='\e[0m'

GROUP=
group() {
    endgroup
    echo "::group::  $1"
    GROUP=1
}
endgroup() {
    if [ -n "$GROUP" ]; then
        echo "::endgroup::"
    fi
    GROUP=
}

#####################################
#  OpenWrt Build Script  #
#####################################

# IP Location
ip_info=`curl -sk https://ip.cooluc.com`;
export isCN=`echo $ip_info | grep -Po 'country_code\":"\K[^"]+'`;

# script url
#export mirror=init.cooluc.com
export mirror=https://raw.githubusercontent.com/ilxp/oR_oprx_build_script/main

# github actions - automatically retrieve `github raw` links
if [ "$(whoami)" = "runner" ] && [ -n "$GITHUB_REPO" ]; then
    export mirror=https://raw.githubusercontent.com/$GITHUB_REPO/main
fi

# github actions - caddy server
#if [ "$(whoami)" = "runner" ] && [ -z "$git_password" ]; then
    #export mirror=http://127.0.0.1:8080
#fi

# private gitea
export gitea=git.cooluc.com

# github mirror
if [ "$isCN" = "CN" ]; then
    #export github="gh-proxy.com/github.com"
	export github="github.com"
else
    export github="github.com"
fi

# Check root
if [ "$(id -u)" = "0" ]; then
    echo -e "${RED_COLOR}Building with root user is not supported.${RES}"
    exit 1
fi

# Start time
starttime=`date +'%Y-%m-%d %H:%M:%S'`
#CURRENT_DATE=$(date +%s)

# 构建时间与版本号，一起作为ONUP判断固件是否更新
export build_date=$(TZ=UTC-8 date +'%Y%m%d%H')  #2026100111 
export short_date=$(TZ=UTC-8 date +'%y.%-m.%-d')  #26.10.1
echo "[ONUP] 编译日期已锁定: ${build_date} (${short_date})"

CURRENT_DATE="${build_date}"

# Cpus
cores=`expr $(nproc) + 1`

# $CURL_BAR
if curl --help | grep progress-bar >/dev/null 2>&1; then
    CURL_BAR="--progress-bar";
fi

SUPPORTED_BOARDS="nanopi-r4s nanopi-r5s nanopi-r76s x86_64 armv8"
if [ -z "$1" ] || ! echo "$SUPPORTED_BOARDS" | grep -qw "$2"; then
    echo -e "\n${RED_COLOR}Building type not specified or unsupported board: '$2'.${RES}\n"
    echo -e "Usage:\n"

    for board in $SUPPORTED_BOARDS; do
        echo -e "$board releases: ${GREEN_COLOR}bash build.sh rc2 $board${RES}"
        echo -e "$board snapshots: ${GREEN_COLOR}bash build.sh dev $board${RES}"
    done
    echo
    exit 1
fi

# Source branch
if [ "$1" = "dev" ]; then
    export branch=openwrt-25.12
    export version=dev
elif [ "$1" = "rc2" ]; then
    latest_release="v$(curl -s $mirror/tags/v25)"
	#latest_release="v$(curl -s https://github.com/openwrt/openwrt/tags | grep -Eo "v[0-9\.]+\-*r*c*[0-9]*.tar.gz" | sed -n '/[2-9][5-9]/p' | sed -n 1p | sed 's/v//g' | sed 's/.tar.gz//g')" 
	#latest_release=v$(curl -s https://api.github.com/repos/openwrt/openwrt/tags | grep -Eo "v25.12.+[0-9\.]" | head -n 1 | sed 's/v//g')  #此处不用引号，调用的时候需要加
	export branch=$latest_release
    export version=rc2
fi

# kernel version
export kernel_version=6.12

# lan
#[ -n "$LAN" ] && export LAN=$LAN || export LAN=192.168.8.1

# platform
case "$2" in
    armv8)
        platform="armv8"
        toolchain_arch="aarch64_generic"
        ;;
    nanopi-r4s)
        platform="rk3399"
        toolchain_arch="aarch64_generic"
        ;;
    nanopi-r5s)
        platform="rk3568"
        toolchain_arch="aarch64_generic"
        ;;
    nanopi-r76s)
        platform="rk3576"
        toolchain_arch="aarch64_generic"
        ;;
    x86_64)
        platform="x86_64"
        toolchain_arch="x86_64"
        ;;
esac
export platform toolchain_arch

# gcc14 & 15
if [ "$USE_GCC13" = y ]; then
    export USE_GCC13=y gcc_version=13
elif [ "$USE_GCC14" = y ]; then
    export USE_GCC14=y gcc_version=14
elif [ "$USE_GCC15" = y ]; then
    export USE_GCC15=y gcc_version=15
elif [ "$USE_GCC16" = y ]; then
    export USE_GCC16=y gcc_version=16
else
    export USE_GCC15=y gcc_version=15
fi
[ "$ENABLE_MOLD" = y ] && export ENABLE_MOLD=y

# build.sh flags
export \
    ENABLE_BPF=$ENABLE_BPF \
    ENABLE_DPDK=$ENABLE_DPDK \
    ENABLE_GLIBC=$ENABLE_GLIBC \
    ENABLE_LRNG=$ENABLE_LRNG \
    KERNEL_CLANG_LTO=$KERNEL_CLANG_LTO \
    ROOT_PASSWORD=$ROOT_PASSWORD

# print version
echo -e "\r\n${GREEN_COLOR}Building $branch${RES}\r\n"
case "$platform" in
    x86_64)
        echo -e "${GREEN_COLOR}Model: x86_64${RES}"
        ;;
    armv8)
        echo -e "${GREEN_COLOR}Model: armsr/armv8${RES}"
        [ "$1" = "rc2" ] && model="armv8"
        ;;
    rk3568)
        echo -e "${GREEN_COLOR}Model: nanopi-r5s/r5c${RES}"
        [ "$1" = "rc2" ] && model="nanopi-r5s"
        ;;
    rk3576)
        echo -e "${GREEN_COLOR}Model: nanopi-r76s${RES}"
        [ "$1" = "rc2" ] && model="nanopi-r76s"
        ;;
    rk3399|*)
        echo -e "${GREEN_COLOR}Model: nanopi-r4s${RES}"
        [ "$1" = "rc2" ] && model="nanopi-r4s"
        ;;
esac

# print build opt
#get_kernel_version=$(curl -s $mirror/tags/kernel-6.18)
#kmod_hash=$(echo -e "$get_kernel_version" | awk -F'HASH-' '{print $2}' | awk '{print $1}' | tail -1 | md5sum | awk '{print $1}')
#kmodpkg_name=$(echo $(echo -e "$get_kernel_version" | awk -F'HASH-' '{print $2}' | awk '{print $1}')~$(echo $kmod_hash)-r1)

###-------采用旧版--------###
#curl -s $mirror/tags/kernel-$kernel_version > kernel.txt
if [ "$1" = "dev" ]; then  #分支-Snapshots
    wget -qO- "https://github.com/openwrt/openwrt/raw/$branch/target/linux/generic/kernel-$kernel_version"  >> kernel.txt
elif [ "$1" = "rc2" ]; then  #最新发布版
    wget -qO- "https://raw.githubusercontent.com/openwrt/openwrt/refs/tags/$branch/target/linux/generic/kernel-$kernel_version"  >> kernel.txt
fi
kmod_hash=$(grep HASH kernel.txt | awk -F'HASH-' '{print $2}' | awk '{print $1}' | md5sum | awk '{print $1}')
kmodpkg_name=$(echo $(grep HASH kernel.txt | awk -F'HASH-' '{print $2}' | awk '{print $1}')~$(echo $kmod_hash)-r1)
rm -f kernel.txt
####---结束----###

echo -e "${GREEN_COLOR}Kernel: $kmodpkg_name ${RES}"
echo -e "${GREEN_COLOR}Date: $CURRENT_DATE${RES}\r\n"
echo -e "${GREEN_COLOR}SCRIPT_URL:${RES} ${BLUE_COLOR}$mirror${RES}\r\n"
echo -e "${GREEN_COLOR}GCC VERSION: $gcc_version${RES}"
print_status() {
    local name="$1"
    local value="$2"
    local true_color="${3:-$GREEN_COLOR}"
    local false_color="${4:-$YELLOW_COLOR}"
    local newline="${5:-}"
    if [ "$value" = "y" ]; then
        echo -e "${GREEN_COLOR}${name}:${RES} ${true_color}true${RES}${newline}"
    else
        echo -e "${GREEN_COLOR}${name}:${RES} ${false_color}false${RES}${newline}"
    fi
}
[ -n "$LAN" ] && echo -e "${GREEN_COLOR}LAN:${RES} $LAN" || echo -e "${GREEN_COLOR}LAN:${RES} 10.0.0.1"
[ -n "$ROOT_PASSWORD" ] \
    && echo -e "${GREEN_COLOR}Default Password:${RES} ${BLUE_COLOR}$ROOT_PASSWORD${RES}" \
    || echo -e "${GREEN_COLOR}Default Password:${RES} (${YELLOW_COLOR}No password${RES})"
[ "$ENABLE_GLIBC" = "y" ] && echo -e "${GREEN_COLOR}Standard C Library:${RES} ${BLUE_COLOR}glibc${RES}" || echo -e "${GREEN_COLOR}Standard C Library:${RES} ${BLUE_COLOR}musl${RES}"
print_status "ENABLE_OTA"        "$ENABLE_OTA"
print_status "ENABLE_DPDK"       "$ENABLE_DPDK"
print_status "ENABLE_MOLD"       "$ENABLE_MOLD"
print_status "ENABLE_BPF"        "$ENABLE_BPF" "$GREEN_COLOR" "$RED_COLOR"
print_status "ENABLE_LTO"        "$ENABLE_LTO" "$GREEN_COLOR" "$RED_COLOR"
print_status "ENABLE_LRNG"       "$ENABLE_LRNG" "$GREEN_COLOR" "$RED_COLOR"
print_status "ENABLE_LOCAL_KMOD" "$ENABLE_LOCAL_KMOD"
print_status "BUILD_FAST"        "$BUILD_FAST"
print_status "ENABLE_CCACHE"     "$ENABLE_CCACHE"
print_status "MINIMAL_BUILD"     "$MINIMAL_BUILD"
print_status "STD_BUILD"         "$STD_BUILD"
print_status "ENABLE_ISTORE"     "$ENABLE_ISTORE"
print_status "KERNEL_CLANG_LTO"  "$KERNEL_CLANG_LTO" "$GREEN_COLOR" "$YELLOW_COLOR" "\n"

# clean old files
rm -rf openwrt master

# openwrt - releases
[ "$(whoami)" = "runner" ] && group "source code"
git clone --depth=1 https://$github/openwrt/openwrt -b $branch
[ "$(whoami)" = "runner" ] && endgroup

if [ -d openwrt ]; then
    cd openwrt
    #curl -Os $mirror/openwrt/patch/key.tar.gz && tar zxf key.tar.gz && rm -f key.tar.gz
    curl -Os $mirror/openwrt/data/patches/key2.tar.gz && tar zxf key2.tar.gz && rm -f key2.tar.gz
	# upx压缩列表：【squashfs格式固件不需要造成双层压缩】
    #curl -s $mirror/openwrt/generic/upx_list.txt -o upx_list.txt
else
    echo -e "${RED_COLOR}Failed to download source code${RES}"
    exit 1
fi

# tags
if [ "$1" = "rc2" ]; then
    git describe --abbrev=0 --tags > version.txt
else
    git branch | awk '{print $2}' > version.txt
fi

# feeds mirror
if [ "$1" = "rc2" ]; then
    packages="^$(grep packages feeds.conf.default | awk -F^ '{print $2}')"
    luci="^$(grep luci feeds.conf.default | awk -F^ '{print $2}')"
    routing="^$(grep routing feeds.conf.default | awk -F^ '{print $2}')"
    telephony="^$(grep telephony feeds.conf.default | awk -F^ '{print $2}')"
else
    packages=";$branch"
    luci=";$branch"
    routing=";$branch"
    telephony=";$branch"
fi
cat > feeds.conf <<EOF
src-git packages https://$code_mirror/openwrt/packages.git$packages
src-git luci https://$code_mirror/openwrt/luci.git$luci
src-git routing https://$code_mirror/openwrt/routing.git$routing
src-git telephony https://$code_mirror/openwrt/telephony.git$telephony
EOF

# Init feeds
[ "$(whoami)" = "runner" ] && group "feeds update -a"
./scripts/feeds update -a
[ "$(whoami)" = "runner" ] && endgroup

[ "$(whoami)" = "runner" ] && group "feeds install -a"
./scripts/feeds install -a
[ "$(whoami)" = "runner" ] && endgroup

# loader dl
if [ -f ../dl.gz ]; then
    tar xf ../dl.gz -C .
fi


###############################################
echo -e "\n${GREEN_COLOR}Patching ...${RES}\n"

curl -sO $mirror/openwrt/scripts/00_system_base.sh
curl -sO $mirror/openwrt/scripts/01_custom_package.sh

chmod 0755 *sh
bash 00_system_base.sh
bash 01_custom_package.sh
#bash 04_remove_upx.sh

rm -f 0*-*.sh
rm -rf ../master

# scripts
scripts=(
  00_system_base.sh
  01_custom_package.sh
  03-convert_translation.sh
  99_clean_build_cache.sh
)
for script in "${scripts[@]}"; do
  curl -sO "$mirror/openwrt/scripts/$script"
done
#if [ -n "$git_password" ] && [ -n "$private_url" ]; then
    #curl -u openwrt:$git_password -sO "$private_url"
#else
    #curl -sO $mirror/openwrt/scripts/10-custom.sh
#fi
chmod 0755 *sh
[ "$(whoami)" = "runner" ] && group "patching openwrt"
bash 00_system_base.sh
bash 01_custom_package.sh
#[ -f "10-custom.sh" ] && bash 10-custom.sh
find feeds -type f -name "*.orig" -exec rm -f {} \;
[ "$(whoami)" = "runner" ] && endgroup

rm -f 0*-*.sh 10-custom.sh

# Load devices Config
if [ "$platform" = "x86_64" ]; then
    curl -s $mirror/openwrt/config/x86/oprx-config.seed > .config
elif [ "$platform" = "rk3568" ]; then
    curl -s $mirror/openwrt/25-config-musl-r5s > .config
elif [ "$platform" = "rk3576" ]; then
    curl -s $mirror/openwrt/25-config-musl-r76s > .config
elif [ "$platform" = "armv8" ]; then
    curl -s $mirror/openwrt/25-config-musl-armsr-armv8 > .config
else
    curl -s $mirror/openwrt/25-config-musl-r4s > .config
fi

# config-common
#if [ "$MINIMAL_BUILD" = "y" ]; then
    #curl -s $mirror/openwrt/25-config-minimal-common >> .config
    #echo 'VERSION_TYPE="minimal"' >> package/base-files/files/usr/lib/os-release
#elif [ "$STD_BUILD" = "y" ]; then
    #curl -s $mirror/openwrt/25-config-std-common >> .config
    #echo 'VERSION_TYPE="standard"' >> package/base-files/files/usr/lib/os-release
#else
    #curl -s $mirror/openwrt/25-config-common >> .config
    #[ "$platform" = "armv8" ] && sed -i '/DOCKER/Id' .config
#fi

# ota
[ "$ENABLE_OTA" = "y" ] && [ "$version" = "rc2" ] && echo 'CONFIG_PACKAGE_luci-app-ota=y' >> .config

# bpf
curl -s $mirror/openwrt/generic/config-bpf >> .config
[ "$ENABLE_BPF" != "y" ] && sed -i '/KERNEL_DEBUG_INFO\|KERNEL_MODULE_ALLOW_BTF/d' .config

# LTO
export ENABLE_LTO=$ENABLE_LTO
[ "$ENABLE_LTO" = "y" ] && curl -s $mirror/openwrt/generic/config-lto >> .config

# glibc
[ "$ENABLE_GLIBC" = "y" ] && {
    curl -s $mirror/openwrt/generic/config-glibc >> .config
    sed -i '/NaiveProxy/d' .config
}

# DPDK
[ "$ENABLE_DPDK" = "y" ] && {
    echo 'CONFIG_PACKAGE_dpdk-tools=y' >> .config
    echo 'CONFIG_PACKAGE_numactl=y' >> .config
}

# istore
[ "$ENABLE_ISTORE" = "y" ] && {
    echo 'CONFIG_PACKAGE_luci-app-store=y' >> .config
    echo 'CONFIG_PACKAGE_luci-app-quickstart=y' >> .config
}

# mold
[ "$ENABLE_MOLD" = "y" ] && echo 'CONFIG_USE_MOLD=y' >> .config

# kernel - CLANG + LTO; Allow CONFIG_KERNEL_CC=clang / clang-18 / clang-xx
if [ "$KERNEL_CLANG_LTO" = "y" ]; then
    echo '# Kernel - CLANG LTO' >> .config
    if [ "$USE_GCC15" = "y" ] || [ "$USE_GCC16" = "y" ] && [ "$ENABLE_CCACHE" = "y" ]; then
        echo 'CONFIG_KERNEL_CC="ccache clang"' >> .config
    else
        echo 'CONFIG_KERNEL_CC="clang"' >> .config
    fi
    echo 'CONFIG_EXTRA_OPTIMIZATION=""' >> .config
    echo '# CONFIG_PACKAGE_kselftests-bpf is not set' >> .config
fi

# kernel - enable LRNG
if [ "$ENABLE_LRNG" = "y" ]; then
    echo -e "\n# Kernel - LRNG" >> .config
    echo "CONFIG_KERNEL_LRNG=y" >> .config
    echo "# CONFIG_PACKAGE_urandom-seed is not set" >> .config
    echo "# CONFIG_PACKAGE_urngd is not set" >> .config
fi

# local kmod
if [ "$ENABLE_LOCAL_KMOD" = "y" ]; then
    echo -e "\n# local kmod" >> .config
    echo "CONFIG_TARGET_ROOTFS_LOCAL_PACKAGES=y" >> .config
fi

# gcc config
echo -e "\n# gcc ${gcc_version}" >> .config
echo -e "CONFIG_DEVEL=y" >> .config
echo -e "CONFIG_TOOLCHAINOPTS=y" >> .config
echo -e "CONFIG_GCC_USE_VERSION_${gcc_version}=y\n" >> .config

# uhttpd
[ "$ENABLE_UHTTPD" = "y" ] && sed -i '/nginx/d' .config && echo 'CONFIG_PACKAGE_ariang=y' >> .config

# not all kmod
[ "$NO_KMOD" = "y" ] && sed -i '/CONFIG_ALL_KMODS=y/d; /CONFIG_ALL_NONSHARED=y/d' .config

# build wwan pkgs for openwrt_core
[ "$OPENWRT_CORE" = "y" ] && curl -s $mirror/openwrt/generic/config-wwan >> .config

# build mt7927-firmware pkgs for openwrt_core
[ "$OPENWRT_CORE" = "y" ] && echo 'CONFIG_PACKAGE_kmod-mt7927-firmware=m' >> .config

# ccache
if [ "$ENABLE_CCACHE" = "y" ]; then
    echo "CONFIG_CCACHE=y" >> .config
    [ "$(whoami)" = "runner" ] && echo "CONFIG_CCACHE_DIR=\"/builder/.ccache\"" >> .config
    [ "$(whoami)" = "sbwml" ] && echo "CONFIG_CCACHE_DIR=\"/home/sbwml/.ccache\"" >> .config
    tools_suffix="_ccache"
fi

# nanopi-r76s
[ "$platform" = "rk3576" ] && {
    sed -i '/samba4/d' .config
    sed -i '/qbittorrent/d' .config
}

# add to core
[ "$OPENWRT_CORE" = "y" ] && curl -s $mirror/openwrt/generic/config-build-only >> .config

# Toolchain Cache
if [ "$BUILD_FAST" = "y" ]; then
    [ "$ENABLE_GLIBC" = "y" ] && LIBC=glibc || LIBC=musl
    [ "$isCN" = "CN" ] && github_proxy="gh-proxy.com/" || github_proxy=""
    echo -e "\n${GREEN_COLOR}Download Toolchain ...${RES}"
    PLATFORM_ID=""
    [ -f /etc/os-release ] && source /etc/os-release
    if [ "$PLATFORM_ID" = "platform:el9" ]; then
        TOOLCHAIN_URL="http://127.0.0.1:8080"
    else
        TOOLCHAIN_URL=https://"$github_proxy"github.com/ilxp/openwrt_caches/releases/download/openwrt-25.12
    fi
    curl -L ${TOOLCHAIN_URL}/toolchain_${LIBC}_${toolchain_arch}_gcc-${gcc_version}${tools_suffix}.tar.zst -o toolchain.tar.zst $CURL_BAR
    echo -e "\n${GREEN_COLOR}Process Toolchain ...${RES}"
    tar -I "zstd" -xf toolchain.tar.zst
    rm -f toolchain.tar.zst
    mkdir bin
    find ./staging_dir/ -name '*' -exec touch {} \; >/dev/null 2>&1
    find ./tmp/ -name '*' -exec touch {} \; >/dev/null 2>&1
fi

# init openwrt config
rm -rf tmp/*
if [ "$BUILD" = "n" ]; then
    exit 0
else
    make defconfig
fi

# Compile
if [ "$BUILD_TOOLCHAIN" = "y" ]; then
    echo -e "\r\n${GREEN_COLOR}Building Toolchain ...${RES}\r\n"
    make -j$cores toolchain/compile || make -j$cores toolchain/compile V=s || exit 1
    mkdir -p toolchain-cache
    [ "$ENABLE_GLIBC" = "y" ] && LIBC=glibc || LIBC=musl
    tar -I "zstd -19 -T$(nproc --all)" -cf toolchain-cache/toolchain_${LIBC}_${toolchain_arch}_gcc-${gcc_version}${tools_suffix}.tar.zst ./{build_dir,dl,staging_dir,tmp}
    echo -e "\n${GREEN_COLOR} Build success! ${RES}"
    exit 0
else
    echo -e "\r\n${GREEN_COLOR}Building OpenWrt ...${RES}\r\n"
    sed -i "/BUILD_DATE/d" package/base-files/files/usr/lib/os-release
    sed -i "/BUILD_ID/aBUILD_DATE=\"$CURRENT_DATE\"" package/base-files/files/usr/lib/os-release
    make -j$cores IGNORE_ERRORS="n m"
fi

# Compile time
endtime=`date +'%Y-%m-%d %H:%M:%S'`
start_seconds=$(date --date="$starttime" +%s);
end_seconds=$(date --date="$endtime" +%s);
SEC=$((end_seconds-start_seconds));

if [ -f bin/targets/*/*/sha256sums ]; then
    echo -e "${GREEN_COLOR} Build success! ${RES}"
    echo -e " Build time: $(( SEC / 3600 ))h,$(( (SEC % 3600) / 60 ))m,$(( (SEC % 3600) % 60 ))s"
else
    echo -e "\n${RED_COLOR} Build error... ${RES}"
    echo -e " Build time: $(( SEC / 3600 ))h,$(( (SEC % 3600) / 60 ))m,$(( (SEC % 3600) % 60 ))s"
    echo
    exit 1
fi

#####ONUP系统升级工具需要API相关函数（json格式）###########

# ============================================================
# onup JSON 辅助函数
# ============================================================
# ---- 转义字符串供 JSON 使用(含首尾引号) ----
# 用法: JSON_ESC "字符串"
JSON_ESC()  { printf '%s' "$1" | jq -Rs .; }

# ---- 从 markdown 文件生成 JSON 字符串(带引号) ----
# 用法: JSON_LOGS "logs.md"
JSON_LOGS() { if [ -f "$1" ]; then jq -Rs . < "$1"; else printf '""'; fi; }

# ============================================================
# 变量定义
# ============================================================
if [ "$1" = "dev" ]; then
    OP_VERSION="${short_date}-${build_date}"    # 如 26.10.1-2026100112

elif [ "$1" = "rc2" ]; then
    VERSION=$(sed 's/v//g' version.txt)
    OP_VERSION="${VERSION}-${build_date}"       # 如 25.12.5-2026100112
fi

Onup_TAG="oR"
Onup_PREFIX="OprX"
Onup_DATE="${build_date}"
Onup_URL="https://github.com/ilxp/oprx-release/releases/download/firmware"

### 日志logs.md的存放目录 ########
# ============================================================
# 从 mirror 远端拉取 logs.md
#   适用场景: build-oprx.sh 通过 bash <(curl ...) 执行,
#             $0 = /dev/fd/63,无法推断本地路径。
#   前提: 脚本仓库是 public,raw URL 可直接访问。
#   logs.md 位置: eS_lede_build_script/logs.md (仓库根)
# ============================================================
LOGS_URL="${mirror}/logs.md"
Onup_LOGS_JSON='""'
if curl -fsSL "$LOGS_URL" -o /tmp/.onup_logs.md 2>/dev/null && [ -s /tmp/.onup_logs.md ]; then
    Onup_LOGS_JSON=$(JSON_LOGS /tmp/.onup_logs.md)
    echo "[onup] 已从远端加载日志: ($(wc -c < /tmp/.onup_logs.md) 字节)"
    rm -f /tmp/.onup_logs.md
else
    echo "[onup] 警告: 无法加载日志: $LOGS_URL" >&2
fi

# ============================================================
# 固件更名:mv + 打印提示
#   _rename_fw <src> <dst>
#   成功返回 0(并打印),失败返回 1(源文件不存在)
# ============================================================
_rename_fw() {
    local src="$1" dst="$2"
    [ -f "$src" ] || return 1
    mv -f "$src" "$dst"
    echo "[onup] 固件已更名为: $(basename "$dst")"
    return 0
}

# ============================================================
# JSON 条目累积器(跨平台共用)
#   _add_json_item <profile> <file>   添加一条(文件不存在则静默跳过)
#   _emit_json      <outfile>         输出所有 profile 的 JSON
# ============================================================
declare -a _JSON_KEYS=()
declare -A _JSON_DATA=()

_add_json_item() {
    local profile="$1" file="$2"
    [ -f "$file" ] || return 0

    local size sha item
    size=$(wc -c < "$file")
    sha=$(sha256sum "$file" | awk '{print $1}')
    item=$(printf '    {\n      "build_date": "%s",\n      "name": "%s",\n      "re_url": "%s",\n      "size": %s,\n      "sha256sum": "%s",\n      "logs": %s\n    }' \
        "$Onup_DATE" "$(basename "$file")" "$Onup_URL" "$size" "$sha" "$Onup_LOGS_JSON")

    if [ -z "${_JSON_DATA[$profile]+x}" ]; then
        _JSON_KEYS+=("$profile")
        _JSON_DATA[$profile]="$item"
    else
        _JSON_DATA[$profile]="${_JSON_DATA[$profile]},
${item}"
    fi
}

_emit_json() {
    local outfile="$1"
    if [ ${#_JSON_KEYS[@]} -eq 0 ]; then
        echo "[onup] 警告: 无固件条目,跳过 $outfile" >&2
        return 1
    fi
    mkdir -p "$(dirname "$outfile")"

    {
        echo "{"
        local i key body
        for i in "${!_JSON_KEYS[@]}"; do
            key="${_JSON_KEYS[$i]}"
            body="${_JSON_DATA[$key]}"
            [ "$i" -gt 0 ] && echo ","
            printf '  "%s": [\n%s\n  ]' "$key" "$body"
        done
        echo
        echo "}"
    } > "$outfile"

    echo "[onup] JSON 文件已生成: $outfile"
}

#####################################################

# ============================================================
# x86_64
# ============================================================
if [ "$platform" = "x86_64" ]; then
    if [ "$NO_KMOD" != "y" ]; then
        cp -a bin/targets/x86/*/packages $kmodpkg_name
        rm -f $kmodpkg_name/Packages*
		
        cp -a bin/packages/x86_64/base/rtl88*a-firmware*.apk $kmodpkg_name/ || true
        [ "$OPENWRT_CORE" = "y" ] && {
            cp -a bin/packages/x86_64/base/*3ginfo*.apk $kmodpkg_name/ || true
            cp -a bin/packages/x86_64/base/*modemband*.apk $kmodpkg_name/ || true
            cp -a bin/packages/x86_64/base/*sms-tool*.apk $kmodpkg_name/ || true
            cp -a bin/packages/x86_64/base/*quectel*.apk $kmodpkg_name/ || true
            cp -a bin/packages/aarch64_generic/base/natflow*.apk $kmodpkg_name/ || true
            cp -a bin/packages/aarch64_generic/base/appfilter*.apk $kmodpkg_name/ || true
            cp -a bin/packages/aarch64_generic/base/luci-app-oaf*.apk $kmodpkg_name/ || true
            cp -a bin/packages/aarch64_generic/base/luci-i18n-oaf*.apk $kmodpkg_name/ || true
        }
        [ "$ENABLE_DPDK" = "y" ] && {
            cp -a bin/packages/x86_64/base/*dpdk*.apk $kmodpkg_name/ || true
            cp -a bin/packages/x86_64/base/*numa*.apk $kmodpkg_name/ || true
        }
		
        bash kmod-sign $kmodpkg_name
        tar zcf x86_64-$kmodpkg_name.tar.gz $kmodpkg_name
        rm -rf $kmodpkg_name
    fi

    # ---- OTA JSON ----
    X86_DIR=$(ls -d bin/targets/x86/64* 2>/dev/null | head -1)

    EFI_NEW="$X86_DIR/$Onup_PREFIX-openwrt-${Onup_TAG}${OP_VERSION}-x86_64-squashfs-combined-uefi.img.gz"
    BIOS_NEW="$X86_DIR/$Onup_PREFIX-openwrt-${Onup_TAG}${OP_VERSION}-x86_64-squashfs-combined-bios.img.gz"

	# 兼容官方/lede 不同版本号前缀：
	#   openwrt-x86-64-generic-...          (snapshot)
	#   openwrt-23.05.2-x86-64-generic-...  (release)
	#   openwrt-24.10.0-rc1-x86-64-generic-...
	EFI_SRC=$(ls "$X86_DIR"/openwrt-*x86-64-generic-squashfs-combined-efi.img.gz 2>/dev/null | head -1)
	BIOS_SRC=$(ls "$X86_DIR"/openwrt-*x86-64-generic-squashfs-combined.img.gz 2>/dev/null | head -1)

    # 重命名固件
    _rename_fw "$EFI_SRC"  "$EFI_NEW"
    _rename_fw "$BIOS_SRC" "$BIOS_NEW"

    _add_json_item "x86_64" "$EFI_NEW"
    #_add_json_item "x86_64" "$BIOS_NEW"
    _emit_json "onup/${Onup_TAG}.json"

    # Backup download cache
    if [ "$isCN" = "CN" ] && [ "$1" = "rc2" ]; then
        rm -rf dl/geo* dl/go-mod-cache
        tar cf ../dl.gz dl
    fi
    exit 0
fi

# ============================================================
# armv8
# ============================================================
if [ "$platform" = "armv8" ]; then
    if [ "$NO_KMOD" != "y" ]; then
        cp -a bin/targets/armsr/armv8*/packages $kmodpkg_name
        rm -f $kmodpkg_name/Packages*
        cp -a bin/packages/aarch64_generic/base/rtl88*a-firmware*.apk $kmodpkg_name/ || true
        [ "$OPENWRT_CORE" = "y" ] && {
            cp -a bin/packages/aarch64_generic/base/*3ginfo*.apk $kmodpkg_name/ || true
            cp -a bin/packages/aarch64_generic/base/*modemband*.apk $kmodpkg_name/ || true
            cp -a bin/packages/aarch64_generic/base/*sms-tool*.apk $kmodpkg_name/ || true
            cp -a bin/packages/aarch64_generic/base/*quectel*.apk $kmodpkg_name/ || true
            cp -a bin/packages/aarch64_generic/base/natflow*.apk $kmodpkg_name/ || true
            cp -a bin/packages/aarch64_generic/base/appfilter*.apk $kmodpkg_name/ || true
            cp -a bin/packages/aarch64_generic/base/luci-app-oaf*.apk $kmodpkg_name/ || true
            cp -a bin/packages/aarch64_generic/base/luci-i18n-oaf*.apk $kmodpkg_name/ || true
        }
        [ "$ENABLE_DPDK" = "y" ] && {
            cp -a bin/packages/aarch64_generic/base/*dpdk*.apk $kmodpkg_name/ || true
            cp -a bin/packages/aarch64_generic/base/*numa*.apk $kmodpkg_name/ || true
        }
        bash kmod-sign $kmodpkg_name
        tar zcf armv8-$kmodpkg_name.tar.gz $kmodpkg_name
        rm -rf $kmodpkg_name
    fi

    # ---- OTA JSON ----
    if [ "$1" = "rc2" ]; then
        ARMV8_DIR=$(ls -d bin/targets/armsr/armv8* 2>/dev/null | head -1)
        NEW="$ARMV8_DIR/$Onup_PREFIX-openwrt-${Onup_TAG}${OP_VERSION}-armsr-armv8-squashfs-combined-efi.img.gz"
        SRC="$ARMV8_DIR/openwrt-armsr-armv8-generic-squashfs-combined-efi.img.gz"

        _rename_fw "$SRC" "$NEW"

        _add_json_item "armsr,armv8" "$NEW"
        _emit_json "onup/${Onup_TAG}.json"
    fi
    exit 0
fi

# ============================================================
# bcm53xx (netgear r8500)
# ============================================================
if [ "$platform" = "bcm53xx" ]; then
    if [ "$NO_KMOD" != "y" ]; then
        cp -fp bin/targets/bcm53xx/generic/packages $kmodpkg_name
        rm -f $kmodpkg_name/Packages*
        cp -fp bin/packages/arm_cortex-a9/base/*firmware*.ipk $kmodpkg_name/
        cp -fp bin/packages/arm_cortex-a9/base/*natflow*.ipk $kmodpkg_name/
        bash kmod-sign $kmodpkg_name
        tar zcf bcm53xx-$kmodpkg_name.tar.gz $kmodpkg_name
        rm -rf $kmodpkg_name
    fi

    # ---- OTA JSON ----
    if [ "$1" = "dev" ]; then
        CHK_SRC=$(ls bin/targets/bcm53xx/generic/*-bcm53xx-generic-netgear_r8500-squashfs.chk 2>/dev/null | head -1)
        if [ -n "$CHK_SRC" ]; then
            CHK_DIR=$(dirname "$CHK_SRC")
            NEW="$CHK_DIR/$Onup_PREFIX-openwrt-${Onup_TAG}${OP_VERSION}-netgear_r8500-squashfs.chk"
            _rename_fw "$CHK_SRC" "$NEW"

            _add_json_item "netgear,r8500" "$NEW"
            _emit_json "onup/${Onup_TAG}.json"
        fi
    fi
    exit 0
fi

# ============================================================
# rockchip (nanopi 系列)
# ============================================================
if [ "$NO_KMOD" != "y" ] && [ "$platform" != "rk3399" ]; then
    cp -a bin/targets/rockchip/armv8*/packages $kmodpkg_name
    rm -f $kmodpkg_name/Packages*
    cp -a bin/packages/aarch64_generic/base/*firmware*.ipk $kmodpkg_name/
    cp -a bin/packages/aarch64_generic/base/*natflow*.ipk $kmodpkg_name/
    bash kmod-sign $kmodpkg_name
    tar zcf aarch64-$kmodpkg_name.tar.gz $kmodpkg_name
    rm -rf $kmodpkg_name
fi

# ---- OTA JSON ----
if [ "$1" = "rc2" ]; then
    R_DIR=$(ls -d bin/targets/rockchip/armv8* 2>/dev/null | head -1)

    case "$model" in
        nanopi-r4s)
            NEW="$R_DIR/$Onup_PREFIX-openwrt-${Onup_TAG}${OP_VERSION}-nanopi-r4s-squashfs-sysupgrade.img.gz"
            SRC="$R_DIR/openwrt-rockchip-armv8-friendlyarm_nanopi-r4s-squashfs-sysupgrade.img.gz"
            _rename_fw "$SRC" "$NEW"
            _add_json_item "friendlyarm,nanopi-r4s" "$NEW"
        ;;
        nanopi-r5s)
            NEW_C="$R_DIR/$Onup_PREFIX-openwrt-${Onup_TAG}${OP_VERSION}-nanopi-r5c-squashfs-sysupgrade.img.gz"
            NEW_S="$R_DIR/$Onup_PREFIX-openwrt-${Onup_TAG}${OP_VERSION}-nanopi-r5s-squashfs-sysupgrade.img.gz"
            SRC_C="$R_DIR/openwrt-rockchip-armv8-friendlyarm_nanopi-r5c-squashfs-sysupgrade.img.gz"
            SRC_S="$R_DIR/openwrt-rockchip-armv8-friendlyarm_nanopi-r5s-squashfs-sysupgrade.img.gz"
            _rename_fw "$SRC_C" "$NEW_C"
            _rename_fw "$SRC_S" "$NEW_S"
            _add_json_item "friendlyarm,nanopi-r5c" "$NEW_C"
            _add_json_item "friendlyarm,nanopi-r5s" "$NEW_S"
        ;;
        nanopi-r76s)
            NEW="$R_DIR/$Onup_PREFIX-openwrt-${Onup_TAG}${OP_VERSION}-nanopi-r76s-squashfs-sysupgrade.img.gz"
            SRC="$R_DIR/openwrt-rockchip-armv8-friendlyarm_nanopi-r76s-squashfs-sysupgrade.img.gz"
            _rename_fw "$SRC" "$NEW"
            _add_json_item "friendlyarm,nanopi-r76s" "$NEW"
        ;;
    esac

    _emit_json "onup/${Onup_TAG}.json"
fi

# Backup download cache
if [ "$isCN" = "CN" ] && [ "$1" = "rc2" ]; then
    rm -rf dl/geo* dl/go-mod-cache
    tar -cf ../dl.gz dl
fi
exit 0

# 很少有人会告诉你为什么要这样做，而是会要求你必须要这样做。
