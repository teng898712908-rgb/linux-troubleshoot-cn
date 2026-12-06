#!/usr/bin/env bash
# 只读采集。报告写到标准输出，由调用者决定是否保存。
set -o pipefail
export LC_ALL=C SYSTEMD_COLORS=0 SYSTEMD_PAGER=cat

usage() {
    cat <<'HELP'
用法：bash 工具/体检.sh [--scan-dir 目录] > 体检报告.txt
在 Linux 本机运行，需要 Bash 和 GNU coreutils 的 timeout。
默认在管理员权限下扫描 /，普通用户扫描自己的 HOME。也可指定疑似占满的挂载点。
大文件扫描限时 20 秒且不跨文件系统。普通用户跳过系统错误日志和监听进程详情。
HELP
}

scan_dir=
while (( $# )); do
    case $1 in
        -h|--help) usage; exit 0 ;;
        --scan-dir)
            if (( $# < 2 )) || [[ -z $2 ]]; then
                printf '错误：--scan-dir 需要目录参数。\n' >&2
                exit 2
            fi
            scan_dir=$2
            shift 2
            ;;
        *)
            printf '错误：未知选项 %s。\n' "$1" >&2
            exit 2
            ;;
    esac
done

if [[ $(uname -s) != Linux ]]; then
    printf '错误：请在要排查的 Linux 主机或 Linux 虚拟机里运行体检。\n' >&2
    exit 2
fi
if ! command -v timeout >/dev/null 2>&1; then
    printf '错误：缺少 GNU coreutils 的 timeout，无法限制采集等待时间。\n' >&2
    exit 2
fi
uid=$(id -u) || exit 2
if [[ -z $scan_dir ]]; then
    if [[ $uid == 0 ]]; then
        scan_dir=/
    else
        scan_dir=${HOME:-$PWD}
    fi
fi
[[ $scan_dir == /* ]] || scan_dir=$PWD/$scan_dir

section() { printf '\n## %s\n' "$1"; }
status() { printf '采集状态：%s\n' "$1"; }
note() { printf '说明：%s\n' "$1"; }
data() {
    if [[ -n $1 ]]; then
        printf '%s\n' "$1" | sed 's/^/  /'
    fi
}

probe() {
    local output code=0
    output=$(timeout -k 2s 8s "$@" 2>/dev/null) || code=$?
    data "$output"
    if (( code == 0 )) && [[ -n $output ]]; then
        status '完成'
    else
        note "采集命令退出码 $code，可能缺组件、权限不足或等待超时。"
        if [[ -n $output ]]; then status '部分'; else status '不可用'; fi
    fi
}

printf 'Linux 排障体检报告 v1\n'
printf '时间（UTC）：%s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
if [[ -r /etc/os-release ]]; then
    printf '发行版：%s\n' "$(sed -n 's/^PRETTY_NAME=//p' /etc/os-release | head -n 1)"
fi
printf '内核：%s\n' "$(uname -r)"
if [[ $uid == 0 ]]; then
    printf '身份：管理员\n'
else
    printf '身份：普通用户\n'
fi

section '磁盘空间'
probe df -lPk

section '磁盘 inode'
probe df -lPi

section '内存'
# /proc/meminfo 比不同版本 free 的列布局更稳定。
probe awk '
    sub(/:$/, "", $1) && $1 ~ /^(MemTotal|MemAvailable|MemFree|SwapTotal|SwapFree)$/ {
        print $1, $2, $3
    }
' /proc/meminfo

section '负载'
load=$(timeout -k 2s 8s awk 'NR == 1 { print "loadavg", $1, $2, $3 }' /proc/loadavg 2>/dev/null)
cpus=$(timeout -k 2s 8s nproc 2>/dev/null) || cpus=
data "$load"
[[ $cpus =~ ^[1-9][0-9]*$ ]] && data "nproc $cpus"
if [[ -n $load && $cpus =~ ^[1-9][0-9]*$ ]]; then
    status '完成'
elif [[ -n $load || $cpus =~ ^[1-9][0-9]*$ ]]; then
    note '缺少负载或可用 CPU 数，无法计算 CPU 归一化负载。'
    status '部分'
else
    status '不可用'
fi

section '监听端口'
if [[ $uid == 0 ]]; then
    port_options=-lntup
else
    port_options=-lntu
    note '普通用户已跳过监听进程详情，仍列出当前网络命名空间可见的端口。'
fi
if command -v ss >/dev/null 2>&1; then
    probe ss "$port_options"
elif command -v netstat >/dev/null 2>&1; then
    note 'ss 不可用，改用 netstat。'
    probe netstat "$port_options"
else
    note '缺少 ss 和 netstat。'
    status '不可用'
fi

section '失败的 systemd 服务'
if command -v systemctl >/dev/null 2>&1; then
    if units=$(timeout -k 2s 8s systemctl list-units --failed --type=service --plain --no-legend --no-pager 2>/dev/null); then
        [[ -n $units ]] && data "$units"
        [[ -z $units ]] && note '当前无失败服务。'
        status '完成'
    else
        data "$units"
        note '无法查询 systemd，可能处于容器、非 systemd 系统或权限受限环境。'
        if [[ -n $units ]]; then status '部分'; else status '不可用'; fi
    fi
else
    note '缺少 systemctl。'
    status '不可用'
fi

section '近期错误日志'
if [[ $uid != 0 ]]; then
    note '普通用户已跳过系统错误日志。'
    status '跳过'
elif command -v journalctl >/dev/null 2>&1 &&
    logs=$(timeout -k 2s 8s journalctl -q -p err --since '24 hours ago' -n 30 --no-pager -o short-iso 2>/dev/null); then
    note 'journal 可见范围内最近 24 小时的 err 及更高优先级，最多 30 条。'
    data "$logs"
    [[ -z $logs ]] && note '此范围未匹配到错误。'
    status '完成'
else
    log_file=
    for candidate in /var/log/syslog /var/log/messages; do
        if [[ -f $candidate && -r $candidate ]]; then
            log_file=$candidate
            break
        fi
    done
    if [[ -n $log_file ]] &&
        logs=$(timeout -k 2s 8s tail -n 2000 -- "$log_file" 2>/dev/null); then
        note "journal 不可用，按关键词筛选 $log_file 末尾 2000 行，最多 30 行，时间跨度随日志而变。"
        matches=$(printf '%s\n' "$logs" | grep -Ei '(^|[^a-z])(error|critical|fatal|panic|failed)([^a-z]|$)' | tail -n 30)
        data "$matches"
        [[ -z $matches ]] && note '此范围未匹配到关键词。'
        status '部分'
    else
        note 'journal 或本地系统日志不可读。'
        status '不可用'
    fi
fi

largest_ten() {
    local record size path i j
    local -a sizes=() paths=()
    while IFS= read -r -d '' record; do
        size=${record%%$'\t'*}
        path=${record#*$'\t'}
        for (( i=0; i<${#sizes[@]}; i++ )); do
            (( size > sizes[i] )) && break
        done
        (( i >= 10 )) && continue
        j=${#sizes[@]}
        (( j > 9 )) && j=9
        for (( ; j>i; j-- )); do
            sizes[j]=${sizes[j-1]}
            paths[j]=${paths[j-1]}
        done
        sizes[i]=$size
        paths[i]=$path
    done
    for (( i=0; i<${#sizes[@]}; i++ )); do
        path=${paths[i]}
        # 保留 UTF-8 路径，含控制字符的特殊文件名用 shell 转义显示。
        if [[ $path == *[[:cntrl:]]* ]]; then
            printf '%s\t%q\n' "${sizes[i]}" "$path"
        else
            printf '%s\t%s\n' "${sizes[i]}" "$path"
        fi
    done
}

section '大文件 Top10'
printf '扫描目录：%q\n' "$scan_dir"
note '同一文件系统内按文件逻辑字节数排序。其他挂载点可用 --scan-dir 单独查。'
if [[ $uid != 0 ]]; then
    note '普通用户仅扫描可访问目录，跳过无权遍历的路径。'
fi
if [[ ! -d $scan_dir || ! -r $scan_dir || ! -x $scan_dir ]]; then
    note '扫描目录不存在或当前身份无权访问。'
    status '跳过'
else
    scan_code=0
    files=$(timeout -k 2s 20s find -H "$scan_dir" -xdev -type f -printf '%s\t%p\0' 2>/dev/null | largest_ten) || scan_code=$?
    data "$files"
    if (( scan_code == 0 )); then
        [[ -z $files ]] && note '此目录下没有可列出的普通文件。'
        status '完成'
    else
        note "扫描超时、遇到不可访问路径或 find 不支持采集参数（退出码 $scan_code）。以上只包含已扫描结果。"
        status '部分'
    fi
fi
