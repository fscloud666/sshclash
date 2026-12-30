# sshclash

专为小闪存、256MB 内存 OpenWrt / ImmortalWrt 路由器（如 **H3C NX30 Pro / MT7981B**）打造的极简透明代理与 GEO 分流工具。

- **极致精简**：砍掉定时更新、脚本更新、多面板与繁杂开关，安装总占用仅 **~11–14 MB**（40MB 闪存装完还剩 ~27MB）。
- **专治 256MB 内存断连与卡顿**：原生 `procd` 守护 + `GOMEMLIMIT=40MiB` + `GOGC=15` + 纯 `nftables` TProxy（不跑 gVisor/TUN），秒级重启不卡机。
- **智能按需分流**：
  - 导入带完整分流的 Clash YAML 订阅 → 完整保留所有策略组与分流规则，按需下库，不浪费空间；
  - 仅导入自建单条节点 → 自动启用内置精简 `.mrs` 国内外 GEO 分流（~1MB）。
- **固定 Zashboard 面板**（~1.5MB）+ **极简 DNS 预设**（默认：国内腾讯+阿里 / 国外 Cloudflare+Google，支持自定义）。

---

## 一键在线安装（参考 ShellCrash）

在路由器 SSH 中直接执行（全系 OpenWrt / ImmortalWrt 硬路由开箱即用）：

```sh
wget -4 --no-check-certificate -O /tmp/install.sh https://fastly.jsdelivr.net/gh/fscloud666/sshclash@main/install.sh && sh /tmp/install.sh
```

备用源：

```sh
wget -4 --no-check-certificate -O /tmp/install.sh https://testingcf.jsdelivr.net/gh/fscloud666/sshclash@main/install.sh && sh /tmp/install.sh
```

*(若路由器只有 `wget` 没有 `curl`，把 `curl -fsSL` 换成 `wget -qO-` 即可)*

安装完成后直接输入：
```sh
sshclash
```

---

## 极简两级菜单

```text
====== sshclash ======
状态: 运行中 | 内存: 24.5MB | 剩余空间: 27M

  1. 开启 / 重启代理
  2. 停止代理
  3. 导入节点
     ├── 1. 自建节点
     ├── 2. 订阅链接
     └── 3. 清空节点
  4. 系统设置
     ├── 1. 面板地址   (Zashboard: http://<路由器IP>:9090/ui)
     └── 2. DNS 预设   (1. 默认 / 2. 自定义)
  0. 退出
```

---

## 卸载

```sh
wget -4 --no-check-certificate -O /tmp/uninstall.sh https://fastly.jsdelivr.net/gh/fscloud666/sshclash@main/uninstall.sh && sh /tmp/uninstall.sh
```
