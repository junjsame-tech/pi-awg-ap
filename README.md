# Wi‑Fi точка доступа с раздельной маршрутизацией через AmneziaWG на Raspberry Pi 3B

![Схема: Wi‑Fi точка доступа с раздельной маршрутизацией через AmneziaWG на Raspberry Pi 3B](scheme.jpeg)

## Описание

Эти скрипты настраивают Raspberry Pi для использования в качестве роутера с разделением трафика (Split Tunneling) между интерфейсам: eth0 для всех подключений и awg0 для подключений к указанным адресам (доменным именам). Это достигается благодаря перехвату "обычных" dns запросов, совпадающих с записями доменов в /etc/dnsmasq.conf Остальной трафик уходит через основной шлюз вашего роутера.

## Установка

> Установка и тестирование проводилось на Raspberry Pi OS Lite (64-bit).
> Образ можно записать с помощью Raspberry Pi Imager: https://www.raspberrypi.com/software/

- подключитесь по SSH;
- установите unzip

```bash
sudo apt-get update && sudo apt-get install -y wget unzip
```
- скачайте и распакуйте архив;

```bash
wget -qO pi-awg-ap.zip https://github.com/junjsame-tech/pi-awg-ap/archive/refs/heads/main.zip
unzip -q pi-awg-ap.zip
mv pi-awg-ap-main pi-awg-ap
```
- установите инструменты AmneziaWG;
```bash
sudo bash pi-awg-ap/awg/install.sh
```
- запустите основной скрипт, с параметром `--awg-conf ~/awg0.conf` он указывает путь к вашему конфигу.
```bash
sudo bash pi-awg-ap/install.sh --awg-conf ~/awg0.conf
```
Все параметры: (Значение по умолчанию)
```bash
 --ssid: # (Pi-AWG) имя сети Wi-Fi
 --passphrase: # (raspberry12345) пароль Wi-Fi (8-63 символа)
 --channel: # (9) канал 1-13
 --country: # (RU) двухбуквенный код страны
 --awg-conf: # (etc/amnezia/amneziawg/awg0.conf) путь к исходному AmneziaWG-конфигу
 --skip-apt: # запрещает установщику запускать apt-get
```

Пример:
```bash
sudo bash ~/pi-awg-ap/install.sh \
  --ssid 'MyAP' \
  --passphrase 'MyStrongPass' \
  --channel 6 \
  --country RU \
  --awg-conf ~/awg0.conf \
  --skip-apt
```

Что делает `install.sh`:

- проверяет зависимости и при необходимости ставит `hostapd`, `dnsmasq-base`, `nftables`, `iw`, `rfkill`, `wireless-regdb`, `network-manager`, `python3`;
- сохраняет текущие конфиги в `/root/pi-setup-backup/install-ГГГГММДД-ЧЧММСС`;
- удаляет старую схему `ap0` (скрипты, dispatcher, unmanaged-конфиг, интерфейс);
- разблокирует Wi-Fi через `rfkill` и устанавливает региональный домен `iw reg set <country>` перед запуском hostapd;
- патчит выбранный/существующий `awg0.conf`: приводит параметры маршрутизации к `Table = off` и `PostUp`/`PreDown` для `fwmark 0x1 → table 100 → awg0`, комментирует активный `DNS =`, сохраняя ключи и параметры обфускации;
- устанавливает конфиги и systemd-юниты, включает автозапуск;
- запускает `nftables`, `hostapd`, `awg-quick@awg0`, `pi-dnsmasq` и проверяет их состояние.

Установка идемпотентна: повторный запуск снова сделает бэкап и переустановит конфиги. После установки рекомендуется проверить перезагрузку:

```bash
sudo reboot
```

Ниже — полное ручное описание схемы и всех команд.

### Установка AmneziaWG (`awg`, `wg`, `amneziawg-go`) из `awg/`

В каталоге `awg/` лежат готовые компоненты AmneziaWG для Raspberry Pi (`aarch64`/`arm64`):

| Файл | Куда ставится |
|---|---|
| `awg/awg` | `/usr/bin/awg` |
| `awg/awg-quick` | `/usr/bin/awg-quick` |
| — (создаётся скриптом) | `/usr/local/bin/wg` — симлинк на `/usr/bin/awg` |
| `awg/amneziawg-go-arm64` | `/usr/local/bin/amneziawg-go` |
| `systemd/awg-quick@.service` | `/etc/systemd/system/awg-quick@.service` |
| `systemd/awg-quick.target` | `/etc/systemd/system/awg-quick.target` |

Установка:

```bash
sudo bash ~/pi-awg-ap/awg/install.sh
```

Что делает скрипт:

- проверяет, что хост — `aarch64`/`arm64`, а все исходные файлы на месте;
- сохраняет существующие файлы в `/root/pi-setup-backup/binaries-ГГГГММДД-ЧЧММСС`;
- устанавливает бинарники и скрипт с правами `755`, юниты systemd — с правами `644`; в `awg-quick@.service` подставляет выбранные пути к `awg`/`awg-quick` и делает `systemctl daemon-reload`;
- проверяет `wg --version`, `awg --version`, `amneziawg-go --version`, синтаксис `awg-quick` (`bash -n`), `awg-quick --help` и `ExecStart` в юните.

Параметры скрипта:

```bash
# каталог для wg и amneziawg-go (по умолчанию /usr/local/bin)
sudo bash ~/pi-awg-ap/awg/install.sh --prefix /usr/local/bin

# каталог для awg и awg-quick (по умолчанию /usr/bin)
sudo bash ~/pi-awg-ap/awg/install.sh --awg-prefix /usr/bin

# каталог для systemd-юнитов (по умолчанию /etc/systemd/system)
sudo bash ~/pi-awg-ap/awg/install.sh --systemd-dir /etc/systemd/system

# пропустить проверку архитектуры (например, для отладки на x86_64)
sudo bash ~/pi-awg-ap/awg/install.sh --ignore-arch

# справка
bash ~/pi-awg-ap/awg/install.sh --help
```

После установки `wg`, `awg`, `awg-quick` и `amneziawg-go` доступны в `PATH`, а `awg-quick@<iface>.service` готов к запуску; корневой `install.sh` включает и запускает `awg-quick@awg0.service`.

## 1. Итоговая схема

```text
Wi‑Fi клиент (192.168.100.x/24, DNS 192.168.100.1)
        │
        │ wlan0: AP "Pi-AWG", WPA2, 192.168.100.1/24
        ▼
Raspberry Pi 3B (raspberrypi)
        │
        ├─ nftables inet pi
        │     ├─ UDP/TCP 53 от клиентов → redirect на локальный dnsmasq
        │     │       ├─ YouTube-домены → DNS через 1.1.1.1 → mark 0x1 → awg0
        │     │       └─ остальные домены → DNS через основной шлюз → eth0
        │     ├─ пакеты к IP из nftset yt4 → mark 0x1 → table 100 → awg0 (+ NAT)
        │     └─ остальной трафик → основная таблица → eth0 (+ NAT)
        │
        ├─ eth0: адрес и шлюз от DHCP (основной uplink)
        └─ awg0: AmneziaWG, Address (awg0.conf) → Endpoint (awg0.conf)
```

### Параметры

| Параметр | Значение |
|---|---|
| SSID | `Pi-AWG` |
| Пароль WPA2 | `raspberry12345` |
| Режим Wi‑Fi | AP на `wlan0` |
| Канал | 9 (2452 МГц), 20 МГц, `country_code=RU` |
| Подсеть клиентов | `192.168.100.0/24` |
| IP Pi на AP | `192.168.100.1/24` |
| DHCP-диапазон | `192.168.100.10` – `192.168.100.200`, маска `/24`, срок 12 ч |
| Шлюз и DNS для клиентов | `192.168.100.1` |
| Основной uplink | `eth0`, адрес и шлюз выдаются DHCP |
| AWG-интерфейс | `awg0`, `Address (awg0.conf)`, endpoint `ip`, MTU 1420 |
| Policy routing | `fwmark 0x1` → table 100 → `default dev awg0` |
| DNS для YouTube | `1.1.1.1:53` внутри AWG |
| DNS для остальных доменов | upstream из `/etc/resolv.conf` (`основной шлюз`) |
| IPv6 клиентов | отключён (`filter-AAAA`, IPv6 на `wlan0` отключён) |

---

## 2. Используемые файлы

| Файл | Назначение |
|---|---|
| `/etc/NetworkManager/conf.d/99-wlan0-unmanaged.conf` | Выводит `wlan0` и `awg0` из управления NetworkManager |
| `/etc/NetworkManager/conf.d/99-wifi-powersave-off.conf` | Отключает Wi‑Fi power save |
| `/etc/sysctl.d/99-pi-router.conf` | `ip_forward=1`, `rp_filter=2` |
| `/usr/local/sbin/wlan0-ap-prepare.sh` | Подготовка `wlan0` перед запуском hostapd |
| `/usr/local/sbin/wlan0-ap-address.sh` | Назначение `192.168.100.1/24` после старта AP |
| `/etc/hostapd/hostapd.conf` | Конфигурация точки доступа |
| `/etc/systemd/system/hostapd.service.d/override.conf` | `ExecStartPre`/`ExecStartPost`, автоперезапуск hostapd |
| `/etc/amnezia/amneziawg/awg0.conf` | Конфиг AmneziaWG + policy routing в `PostUp`/`PreDown` |
| `/etc/dnsmasq.conf` | DHCP, DNS, split-домены, `nftset` |
| `/etc/systemd/system/pi-dnsmasq.service` | Собственный unit dnsmasq |
| `/etc/systemd/system/awg-quick@.service` | systemd unit AmneziaWG (устанавливается из `awg/`) |
| `/etc/systemd/system/awg-quick.target` | target для `awg-quick` |
| `/usr/bin/awg`, `/usr/bin/awg-quick` | Утилиты AmneziaWG |
| `/usr/local/bin/wg`, `/usr/local/bin/amneziawg-go` | Симлинк `wg` на `/usr/bin/awg` и userspace-реализация AmneziaWG |
| `/etc/nftables.conf` | NAT, перехват DNS, маркировка YouTube, MSS clamp |
| `/etc/logrotate.d/pi-dnsmasq` | Ротация `/var/log/dnsmasq.log` |
| `/root/pi-setup-backup/install-ГГГГММДД-ЧЧММСС/` | Бэкапы перезаписанных конфигов (с сохранением путей) |
| `/root/pi-setup-backup/awg0.conf.orig` | Бэкап AWG-конфига при ручном бэкапе из раздела 3 |

### Версии ПО на Pi

- `hostapd` 2.10
- `dnsmasq` 2.90, `/usr/sbin/dnsmasq`, скомпилирован с поддержкой `nftset` (пакет `dnsmasq-base`)
- `nftables` 1.0.6
- `iw` 5.19
- `amneziawg-go` в `/usr/local/bin/amneziawg-go`
- `awg` и `awg-quick` в `/usr/bin/` (в этой сборке `awg-quick` читает конфиг из `/etc/amnezia/amneziawg/<iface>.conf`)

Проверка:

```bash
/usr/sbin/hostapd -v
/usr/sbin/dnsmasq --version
/usr/sbin/nft --version
/usr/sbin/iw --version
awg --version
```

В выводе `dnsmasq --version` должна быть опция `nftset`.

---

## 3. Резервные копии

`install.sh` автоматически сохраняет все перезаписываемые конфиги в `/root/pi-setup-backup/install-ГГГГММДД-ЧЧММСС/` с сохранением путей, а `awg/install.sh` — бинарники и systemd-юниты в `/root/pi-setup-backup/binaries-ГГГГММДД-ЧЧММСС/`.

Для ручного бэкапа ключевых конфигов с суффиксом `.orig`:

```bash
sudo mkdir -p /root/pi-setup-backup
for f in \
  /etc/amnezia/amneziawg/awg0.conf \
  /etc/hostapd/hostapd.conf \
  /etc/dnsmasq.conf \
  /etc/nftables.conf; do
  [ -f "$f" ] && sudo cp -a "$f" "/root/pi-setup-backup/$(basename "$f").orig" || true
done
```

---

## 4. NetworkManager

`wlan0` выводится из управления NetworkManager, чтобы он не мешал hostapd. `eth0` остаётся под управлением NetworkManager и получает адрес по DHCP. Power save отключается.

```bash
sudo tee /etc/NetworkManager/conf.d/99-wlan0-unmanaged.conf >/dev/null <<'EOF'
[keyfile]
unmanaged-devices=interface-name:wlan0;interface-name:awg0
EOF

sudo tee /etc/NetworkManager/conf.d/99-wifi-powersave-off.conf >/dev/null <<'EOF'
[connection]
wifi.powersave = 2
EOF

# Применить без перезагрузки (SSH через eth0 может кратковременно прерваться)
sudo nmcli device set wlan0 managed no 2>/dev/null || true
sudo systemctl restart NetworkManager
```

Проверка:

```bash
nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device
nmcli -f NAME,TYPE,DEVICE,AUTOCONNECT connection show
```

Ожидается: `eth0:ethernet:connected:Проводное соединение 1`, `wlan0:wifi:unmanaged`.

---

## 5. Маршрутизация и sysctl

```bash
sudo tee /etc/sysctl.d/99-pi-router.conf >/dev/null <<'EOF'
# Raspberry Pi router / YouTube via AmneziaWG
net.ipv4.ip_forward = 1
# Loose reverse-path filtering: traffic is split between awg0 and main uplink
net.ipv4.conf.all.rp_filter = 2
net.ipv4.conf.default.rp_filter = 2
EOF

sudo sysctl --system
```

Проверка:

```bash
sysctl net.ipv4.ip_forward net.ipv4.conf.all.rp_filter net.ipv4.conf.default.rp_filter
```

Ожидается `ip_forward = 1`, `rp_filter = 2`.

---

## 6. Точка доступа hostapd на wlan0

### 6.1. Подготовительные скрипты

`/usr/local/sbin/wlan0-ap-prepare.sh`:

```bash
sudo tee /usr/local/sbin/wlan0-ap-prepare.sh >/dev/null <<'EOF'
#!/bin/bash
set -euo pipefail
IW=/usr/sbin/iw
IP=/usr/sbin/ip
RFKILL=/usr/sbin/rfkill
IFACE=wlan0

# wlan0 is dedicated to the AP (NetworkManager must not manage it).
# Reset any stale configuration before hostapd takes over.
# systemd-rfkill may restore a saved soft-block on boot, so unblock explicitly.
if [ -x "$RFKILL" ]; then
    "$RFKILL" unblock wifi || true
fi
$IP link set "$IFACE" down || true
$IP addr flush dev "$IFACE" || true
# Keep the interface in AP mode; hostapd will bring it up and configure the BSS.
$IW dev "$IFACE" set type __ap 2>/dev/null || true
exit 0
EOF

sudo chmod 755 /usr/local/sbin/wlan0-ap-prepare.sh
```

`/usr/local/sbin/wlan0-ap-address.sh`:

```bash
sudo tee /usr/local/sbin/wlan0-ap-address.sh >/dev/null <<'EOF'
#!/bin/bash
set -euo pipefail
IP=/usr/sbin/ip
SYSCTL=/usr/sbin/sysctl
IFACE=wlan0

# Assign the AP gateway address after hostapd has enabled the BSS
$SYSCTL -qw "net.ipv6.conf.${IFACE}.disable_ipv6=1" || true
$IP addr replace 192.168.100.1/24 dev "$IFACE"
$IP link set "$IFACE" up
exit 0
EOF

sudo chmod 755 /usr/local/sbin/wlan0-ap-address.sh
```

### 6.2. Конфиг hostapd

```bash
sudo tee /etc/hostapd/hostapd.conf >/dev/null <<'EOF'
interface=wlan0
driver=nl80211
ctrl_interface=/run/hostapd
ctrl_interface_group=0
ssid=Pi-AWG
country_code=RU
hw_mode=g
channel=9
ieee80211n=1
wmm_enabled=1
ht_capab=[SHORT-GI-20]
wpa=2
wpa_passphrase=raspberry12345
wpa_key_mgmt=WPA-PSK
rsn_pairwise=CCMP
auth_algs=1
ignore_broadcast_ssid=0
EOF

sudo chmod 600 /etc/hostapd/hostapd.conf
```

### 6.3. systemd override для hostapd

```bash
sudo mkdir -p /etc/systemd/system/hostapd.service.d
sudo tee /etc/systemd/system/hostapd.service.d/override.conf >/dev/null <<'EOF'
[Service]
ExecStartPre=/usr/local/sbin/wlan0-ap-prepare.sh
ExecStartPost=/usr/local/sbin/wlan0-ap-address.sh
Restart=on-failure
RestartSec=5
EOF
```

### 6.4. Запуск hostapd

```bash
sudo systemctl daemon-reload
sudo systemctl reset-failed hostapd.service 2>/dev/null || true
sudo systemctl unmask hostapd.service 2>/dev/null || true
sudo rfkill unblock wifi 2>/dev/null || true
sudo iw reg set RU 2>/dev/null || true
sudo systemctl enable hostapd.service
sudo systemctl restart hostapd.service
```

Проверка:

```bash
systemctl is-active hostapd
systemctl is-enabled hostapd
ip -br addr show wlan0
/usr/sbin/iw dev wlan0 info | grep -E 'ssid|type|channel|addr'
journalctl -u hostapd.service -b --no-pager -n 20
```

Ожидается: `wlan0 UP 192.168.100.1/24`, `ssid Pi-AWG`, `type AP`, `channel 9`, в журнале `AP-ENABLED`.

Чтобы изменить SSID/пароль/канал, отредактируйте `/etc/hostapd/hostapd.conf` и выполните:

```bash
sudo systemctl restart hostapd.service
```

---

## 7. AmneziaWG и policy routing

Файл `/etc/amnezia/amneziawg/awg0.conf` должен иметь `Table = off`, чтобы `awg-quick` не создавал стандартный `default`-маршрут через туннель. Вместо этого policy routing настраивается в `PostUp`/`PreDown`.

Секретные ключи находятся в рабочем файле и бэкапе, созданном `install.sh` (`/root/pi-setup-backup/install-ГГГГММДД-ЧЧММСС/etc/amnezia/amneziawg/awg0.conf`), либо в `/root/pi-setup-backup/awg0.conf.orig` после ручного бэкапа из раздела 3.

`patch-awg.py` комментирует активный `DNS =` и заменяет только параметры маршрутизации (`Table`, `PostUp`, `PreDown`); ключи и параметры обфускации сохраняются. `AllowedIPs = 0.0.0.0/0, ::/0` оставлен, но маршрут по умолчанию создаётся не `awg-quick`, а через table 100 по метке `0x1`.

Права и запуск:

```bash
sudo chmod 600 /etc/amnezia/amneziawg/awg0.conf
sudo systemctl daemon-reload
sudo systemctl enable awg-quick@awg0.service
sudo systemctl restart awg-quick@awg0.service
```

Проверка:

```bash
systemctl is-active awg-quick@awg0
sudo awg show awg0
ip -4 rule show
ip -4 route show table 100
ip -4 route
```

Ожидается:

- `latest handshake` обновляется;
- в `ip rule`: `from all fwmark 0x1 lookup 100`;
- в table 100: `default dev awg0 scope link`;
- основной `default` идёт через `eth0` (например, `default via основной шлюз dev eth0`).

Проверка, что DNS-запрос к `1.1.1.1` уходит в туннель:

```bash
ip route get 1.1.1.1 mark 1
```

Ожидается `dev awg0 ... table 100 mark 0x1`.

---

## 8. dnsmasq: DHCP, split-DNS и nftset

### 8.1. Конфиг

```bash
sudo tee /etc/dnsmasq.conf >/dev/null <<'EOF'
# dnsmasq for Raspberry Pi transparent AP
# Run as root so nftset updates (requires CAP_NET_ADMIN) work
user=root
pid-file=/run/pi-dnsmasq.pid

# Listen on the AP interface only
interface=wlan0
bind-interfaces

# DHCP for WiFi clients
dhcp-range=192.168.100.10,192.168.100.200,255.255.255.0,12h
dhcp-option=option:router,192.168.100.1
dhcp-option=option:dns-server,192.168.100.1

# Clients are IPv4-only
filter-AAAA

# Non-YouTube domains use the default upstream from /etc/resolv.conf
# (the main gateway/network). YouTube domains are sent to Cloudflare 1.1.1.1
# inside the AmneziaWG tunnel (nftables marks 1.1.1.1:53 -> awg0).
server=/youtube.com/youtu.be/googlevideo.com/ytimg.com/ggpht.com/youtube-nocookie.com/youtubekids.com/youtubemusic.com/yt.be/youtubei.googleapis.com/youtube.googleapis.com/1.1.1.1

# Resolved YouTube IPv4 addresses go into the nftables set inet pi yt4
nftset=/youtube.com/youtu.be/googlevideo.com/ytimg.com/ggpht.com/youtube-nocookie.com/youtubekids.com/youtubemusic.com/yt.be/youtubei.googleapis.com/youtube.googleapis.com/4#inet#pi#yt4

# Query logging for diagnostics
log-queries
log-facility=/var/log/dnsmasq.log
EOF
```

Пояснения:

- `user=root` нужен, чтобы dnsmasq мог обновлять nftables set `yt4`.
- `server=/.../1.1.1.1` отправляет перечисленные домены и их поддомены на `1.1.1.1`.
- Остальные домены идут на nameserver из `/etc/resolv.conf` основной шлюз.
- `nftset=.../4#inet#pi#yt4` добавляет IPv4-адреса ответов для YouTube-доменов в set `yt4` таблицы `inet pi`; timeout элементов — 24 часа.
- `filter-AAAA` скрывает IPv6-записи от клиентов.

### 8.2. Собственный systemd unit

```bash
sudo tee /etc/systemd/system/pi-dnsmasq.service >/dev/null <<'EOF'
[Unit]
Description=dnsmasq DNS/DHCP for Raspberry Pi WiFi AP
After=network.target nftables.service hostapd.service
Wants=hostapd.service
Requires=nftables.service

[Service]
Type=simple
ExecStart=/usr/sbin/dnsmasq --keep-in-foreground --conf-file=/etc/dnsmasq.conf
Restart=on-failure
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
```

Ротация лога:

```bash
sudo tee /etc/logrotate.d/pi-dnsmasq >/dev/null <<'EOF'
/var/log/dnsmasq.log {
    weekly
    rotate 2
    compress
    delaycompress
    missingok
    notifempty
    copytruncate
}
EOF
```

Запуск:

```bash
sudo systemctl daemon-reload
sudo systemctl enable pi-dnsmasq.service
sudo systemctl restart pi-dnsmasq.service
```

> Из-за `Requires=nftables.service` команда `systemctl restart nftables` может автоматически перезапустить и `pi-dnsmasq`. Это нормально.

Проверка:

```bash
systemctl is-active pi-dnsmasq
sudo ss -lunp | grep ':53 '
sudo tail -n 20 /var/log/dnsmasq.log
```

Ожидается прослушивание `192.168.100.1:53` и `127.0.0.1:53`, процесс запущен от `root`.

---

## 9. nftables

Файл `/etc/nftables.conf`:

```bash
sudo tee /etc/nftables.conf >/dev/null <<'EOF'
#!/usr/sbin/nft -f

flush ruleset

table inet pi {
    set yt4 {
        type ipv4_addr
        flags timeout
        timeout 24h
        size 65536
    }

    # NAT: transparently intercept all plain DNS from WiFi clients
    chain prerouting {
        type nat hook prerouting priority dstnat; policy accept;
        iifname "wlan0" udp dport 53 redirect to :53
        iifname "wlan0" tcp dport 53 redirect to :53
    }

    # Mark YouTube traffic for AWG routing. Must be a non-NAT prerouting chain,
    # because NAT hooks are only traversed by the first packet of a connection.
    chain prerouting_mark {
        type filter hook prerouting priority mangle; policy accept;
        iifname "wlan0" ip daddr @yt4 meta mark set 0x1
    }

    # DNS queries from local dnsmasq to 1.1.1.1 must go through the AWG tunnel
    chain output {
        type route hook output priority mangle; policy accept;
        ip daddr 1.1.1.1 udp dport 53 meta mark set 0x1
        ip daddr 1.1.1.1 tcp dport 53 meta mark set 0x1
    }

    chain forward {
        type filter hook forward priority filter; policy accept;
        ct state established,related accept
        iifname "wlan0" oifname "awg0" accept
        iifname "wlan0" accept
    }

    chain postrouting {
        type nat hook postrouting priority srcnat; policy accept;
        # NAT towards AWG and towards the main uplink (eth0)
        oifname "awg0" masquerade
        ip saddr 192.168.100.0/24 oifname != "wlan0" masquerade
    }

    chain mss {
        type filter hook postrouting priority mangle; policy accept;
        tcp flags syn tcp option maxseg size set rt mtu
    }
}
EOF
```

Что делает конфиг:

1. `prerouting` (`nat`, `dstnat`): весь plain DNS от клиентов `wlan0` (UDP и TCP порт 53) перенаправляется на локальный dnsmasq.
2. `prerouting_mark` (`filter`, `mangle`): пакеты от `wlan0` к IP из `@yt4` получают `fwmark 0x1`. Это отдельная не-NAT цепочка, потому что NAT-хук посещается только первым пакетом соединения.
3. `output` (`route`, `mangle`): DNS-запросы самого dnsmasq к `1.1.1.1:53` получают метку `0x1` и уходят в AWG.
4. `forward`: разрешает established/related, трафик `wlan0 → awg0` и `wlan0 → любой`.
5. `postrouting` (`nat`, `srcnat`): masquerade в `awg0` и masquerade для клиентской подсети при выходе через любой интерфейс, кроме `wlan0` (сейчас это `eth0`).
6. `mss` (`filter`, `mangle`): принудительно выставляет TCP MSS по PMTU (`awg0` MTU 1420 → MSS 1380), чтобы избежать проблем с PMTU/фрагментацией.

Применение и проверка:

```bash
sudo nft -c -f /etc/nftables.conf
sudo systemctl enable nftables.service
sudo systemctl restart nftables.service

sudo /usr/sbin/nft list ruleset
sudo /usr/sbin/nft list chain inet pi prerouting
sudo /usr/sbin/nft list chain inet pi prerouting_mark
sudo /usr/sbin/nft list chain inet pi output
sudo /usr/sbin/nft list chain inet pi postrouting
sudo /usr/sbin/nft list chain inet pi mss
sudo /usr/sbin/nft list set inet pi yt4
```

> `flush ruleset` в начале файла удаляет все ранее загруженные правила nftables. Не добавляйте туда чужие правила без переноса в `table inet pi`.

---

## 10. Проверка DNS

Запрос к `192.168.100.1` для YouTube-домена должен вернуть `rcode=0` и добавить IPv4-адреса в `yt4`. Запрос к обычному домену должен резолвиться через `основной шлюз` и не попадать в `yt4`.

```bash
python3 - <<'PY'
import socket, struct, random

def query(name, server="192.168.100.1", timeout=8):
    tid = random.randrange(65536)
    q = struct.pack("!HHHHHH", tid, 0x0100, 1, 0, 0, 0)
    for part in name.split("."):
        b = part.encode()
        q += bytes([len(b)]) + b
    q += b"\0" + struct.pack("!HH", 1, 1)
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.settimeout(timeout)
    s.sendto(q, (server, 53))
    try:
        d, _ = s.recvfrom(2048)
    except Exception as e:
        print(f"{name}: ERR {e}")
        return
    an = struct.unpack("!H", d[6:8])[0]
    print(f"{name}: rcode={d[3] & 0xf} answers={an}")

for name in ["www.youtube.com", "i.ytimg.com", "example.com"]:
    query(name)
PY

sudo /usr/sbin/nft list set inet pi yt4
sudo tail -n 20 /var/log/dnsmasq.log
```

Также можно проверить, что DNS-запрос к `1.1.1.1` с Pi идёт через `awg0`:

```bash
ip route get 1.1.1.1 mark 1
```

Ожидается `dev awg0 ... table 100 mark 0x1`.

---

## 11. Проверка маршрутизации HTTPS (тест через veth/netns)

Этот тест имитирует клиента за Pi без реального Wi‑Fi-клиента: создаёт `veth` и network namespace, добавляет временные правила для тестового интерфейса, проверяет HTTPS к YouTube через AWG и HTTPS к `1.1.1.1` через основной uplink. После завершения временные правила удаляются, а `/etc/nftables.conf` загружается заново.

```bash
sudo tee /tmp/test-forward-wlan0.sh >/dev/null <<'EOF'
#!/bin/bash
set -u
cleanup() {
    ip netns del clitest 2>/dev/null || true
    ip link del veth-pi 2>/dev/null || true
    nft flush ruleset 2>/dev/null || true
    nft -f /etc/nftables.conf 2>/dev/null || true
}
trap cleanup EXIT

YT_IP="$(getent ahostsv4 www.youtube.com | awk 'NR == 1 {print $1}')"
if [ -z "$YT_IP" ]; then
    echo "failed to resolve www.youtube.com" >&2
    exit 1
fi
echo "YouTube test IP: $YT_IP"
nft list set inet pi yt4 2>/dev/null | grep -q "$YT_IP" || nft add element inet pi yt4 "{ $YT_IP }"

ip netns add clitest
ip link add veth-pi type veth peer name veth-cli
ip link set veth-cli netns clitest
ip addr add 10.99.0.1/24 dev veth-pi
ip link set veth-pi up
ip netns exec clitest ip link set lo up
ip netns exec clitest ip link set veth-cli up
ip netns exec clitest ip addr add 10.99.0.2/24 dev veth-cli
ip netns exec clitest ip route add default via 10.99.0.1

# Временные аналоги правил для wlan0 на тестовом veth
nft add rule inet pi prerouting_mark iifname "veth-pi" ip daddr @yt4 meta mark set 0x1
nft add rule inet pi forward iifname "veth-pi" accept
nft add rule inet pi postrouting ip saddr 10.99.0.0/24 oifname != "veth-pi" masquerade

https_check() {
    local ip="$1" host="$2"
    ip netns exec clitest python3 - "$ip" "$host" <<'PY'
import socket, ssl, sys, time

ip, host = sys.argv[1], sys.argv[2]
start = time.monotonic()
try:
    ctx = ssl._create_unverified_context()
    with socket.create_connection((ip, 443), timeout=20) as sock:
        with ctx.wrap_socket(sock, server_hostname=host) as tls:
            tls.sendall(
                f"GET / HTTP/1.1\r\nHost: {host}\r\nConnection: close\r\n"
                "User-Agent: pi-awg-ap-test\r\n\r\n".encode()
            )
            line = tls.recv(4096).split(b"\r\n", 1)[0].decode(errors="replace")
            print(f"{host} {line} time={time.monotonic() - start:.3f}")
except Exception as exc:
    print(f"{host} FAILED: {exc}", file=sys.stderr)
    raise SystemExit(1)
PY
}

echo "=== YouTube HTTPS via AWG ==="
BEFORE=$(awg show awg0 transfer 2>/dev/null || echo 0)
https_check "$YT_IP" www.youtube.com || echo "youtube request failed rc=$?"
AFTER=$(awg show awg0 transfer 2>/dev/null || echo 0)
echo "AWG transfer before: $BEFORE"
echo "AWG transfer after:  $AFTER"

echo "=== Non-YouTube HTTPS via main uplink ==="
https_check 1.1.1.1 1.1.1.1 || echo "cloudflare request failed rc=$?"
AFTER2=$(awg show awg0 transfer 2>/dev/null || echo 0)
echo "AWG transfer after non-YouTube: $AFTER2"

echo "=== Route lookups from Pi for client addresses ==="
ip route get "$YT_IP" from 10.99.0.2 iif veth-pi mark 1 2>&1 || true
ip route get 1.1.1.1 from 10.99.0.2 iif veth-pi 2>&1 || true
EOF

sudo chmod +x /tmp/test-forward-wlan0.sh
sudo /tmp/test-forward-wlan0.sh
```

Ожидаемые результаты:

- `www.youtube.com HTTP/1.1 200 ...`, счётчики `awg show awg0 transfer` заметно растут;
- `1.1.1.1 HTTP/1.1 301 ...`, трафик AWG при этом не растёт (допустимы единичные служебные байты keepalive);
- `ip route get "$YT_IP" ... mark 1` → `dev awg0 table 100 mark 0x1`;
- `ip route get 1.1.1.1 ...` → `via основной шлюз dev eth0`.

После теста набор `yt4` очищается, так как nftables перезагружается из `/etc/nftables.conf`. Для повторного теста сначала выполните DNS-запрос к YouTube-домену или снова добавьте IP в `yt4`.

---

## 12. Комплексная проверка состояния

```bash
date; uptime

for s in hostapd pi-dnsmasq nftables awg-quick@awg0 NetworkManager; do
    printf '%s: active=%s enabled=%s\n' \
        "$s" "$(systemctl is-active "$s")" "$(systemctl is-enabled "$s" 2>/dev/null)"
done

ip -br addr
ip -4 route
ip -4 rule show
ip -4 route show table 100

/usr/sbin/iw dev wlan0 info | grep -E 'addr|ssid|type|channel'
sudo awg show awg0
sudo ss -lunp | grep ':53 '

sudo nft list ruleset
sudo tail -n 20 /var/log/dnsmasq.log
```

Ожидаемые ключевые пункты:

- все сервисы `active` и `enabled`;
- `eth0 UP IP DHCP`, default via `основной шлюз`;
- `wlan0 UP 192.168.100.1/24`, `type AP`, `ssid Pi-AWG`;
- `awg0` с обновлённым handshake;
- `fwmark 0x1 lookup 100`, table 100 `default dev awg0`;
- dnsmasq слушает `192.168.100.1:53` и `127.0.0.1:53`.

---

## 13. Проверка после перезагрузки

```bash
sudo reboot
```

После возврата SSH на `IP DHCP`:

```bash
uptime
for s in hostapd pi-dnsmasq nftables awg-quick@awg0 NetworkManager; do
    printf '%s: active=%s enabled=%s\n' \
        "$s" "$(systemctl is-active "$s")" "$(systemctl is-enabled "$s" 2>/dev/null)"
done
ip -br addr show wlan0
/usr/sbin/iw dev wlan0 info | grep -E 'ssid|type|channel'
sudo awg show awg0 | grep -E 'endpoint|handshake|transfer'
sudo ss -lunp | grep ':53 '
journalctl -u hostapd.service -b --no-pager -n 8
```

На реальном Wi‑Fi-клиенте:

1. Подключиться к сети `Pi-AWG` с паролем `raspberry12345`.
2. Убедиться, что клиент получил адрес из `192.168.100.10–200`, шлюз и DNS `192.168.100.1`.
3. Открыть YouTube — трафик должен идти через AWG; остальные сайты — через `eth0`.
4. При необходимости проверить на Pi:
   ```bash
   sudo /usr/sbin/nft list set inet pi yt4
   sudo awg show awg0
   sudo tail -f /var/log/dnsmasq.log
   ```

---

## 14. Диагностика и типичные проблемы

### AP не поднимается

```bash
systemctl status hostapd --no-pager
journalctl -u hostapd -b --no-pager -n 50
nmcli device status
ip link show wlan0
/usr/sbin/iw dev wlan0 info
```

Проверить:

- `sudo rfkill list wifi` — если `Soft blocked: yes` (systemd-rfkill восстанавливает сохранённую блокировку после перезагрузки), `wlan0-ap-prepare.sh` должен сам выполнять `rfkill unblock wifi` перед стартом hostapd;
- `wlan0` имеет состояние `unmanaged` в NetworkManager;
- нет процессов старой схемы `ap0-prepare.sh` / `sync-ap-channel.sh`;
- `/etc/hostapd/hostapd.conf` доступен и имеет `interface=wlan0`;
- при необходимости перезапустить:
  ```bash
  sudo systemctl reset-failed hostapd.service
  sudo systemctl restart hostapd.service
  ```

### Клиент подключился, но нет DHCP/DNS

```bash
systemctl status pi-dnsmasq --no-pager
journalctl -u pi-dnsmasq -b --no-pager -n 50
sudo ss -lunp | grep ':53 '
sudo tail -n 50 /var/log/dnsmasq.log
```

Убедиться, что `wlan0` имеет адрес `192.168.100.1/24` и в `dnsmasq.conf` указано `interface=wlan0`.

### YouTube не идёт через AWG

```bash
systemctl status awg-quick@awg0 --no-pager
sudo awg show awg0
ip -4 rule show
ip -4 route show table 100
sudo /usr/sbin/nft list set inet pi yt4
sudo /usr/sbin/nft list chain inet pi output
sudo /usr/sbin/nft list chain inet pi prerouting_mark
sudo tail -n 50 /var/log/dnsmasq.log
```

Проверить, что:

- handshake с AWG есть;
- правило `fwmark 0x1 lookup 100` присутствует;
- в table 100 есть `default dev awg0`;
- после DNS-запроса к YouTube IP появились в `yt4`;
- в `output` есть маркировка `1.1.1.1:53`.

При необходимости посмотреть трассировку nftables:

```bash
sudo nft monitor trace
```

(для трассировки нужно временно добавить `meta nftrace set 1` в соответствующее правило).

### Остальной трафик не идёт в интернет

Проверить, что `eth0` подключён и имеет default route:

```bash
ip -br addr show eth0
ip route
ping -c 2 основной шлюз
```

### SSID/пароль/канал

Отредактировать `/etc/hostapd/hostapd.conf`, затем:

```bash
sudo systemctl restart hostapd.service
```

---

## 15. Откат изменений

Если нужно вернуть исходное состояние (потребуется доступ к Pi по Ethernet/локально):

```bash
sudo systemctl disable --now pi-dnsmasq.service hostapd.service
sudo systemctl disable --now nftables.service
sudo systemctl disable --now awg-quick@awg0.service

sudo rm -f /etc/NetworkManager/conf.d/99-wlan0-unmanaged.conf
sudo rm -f /etc/NetworkManager/conf.d/99-wifi-powersave-off.conf
sudo rm -f /etc/systemd/system/hostapd.service.d/override.conf
sudo rm -f /etc/systemd/system/pi-dnsmasq.service
sudo rm -f /etc/systemd/system/awg-quick@.service /etc/systemd/system/awg-quick.target
sudo rm -f /usr/local/sbin/wlan0-ap-prepare.sh /usr/local/sbin/wlan0-ap-address.sh
sudo rm -f /etc/sysctl.d/99-pi-router.conf
sudo rm -f /etc/dnsmasq.conf /etc/nftables.conf /etc/logrotate.d/pi-dnsmasq
sudo rm -f /etc/hostapd/hostapd.conf

# Укажите актуальный путь из вывода install.sh (строка «Backup: ...»)
BACKUP=/root/pi-setup-backup/install-ГГГГММДД-ЧЧММСС
if [ -f "$BACKUP/etc/amnezia/amneziawg/awg0.conf" ]; then
  sudo cp -a "$BACKUP/etc/amnezia/amneziawg/awg0.conf" /etc/amnezia/amneziawg/awg0.conf
  sudo chmod 600 /etc/amnezia/amneziawg/awg0.conf
fi
# Остальные перезаписанные конфиги при необходимости верните из $BACKUP вручную
# (структура каталогов внутри бэкапа повторяет пути от /).

sudo systemctl daemon-reload
sudo systemctl restart NetworkManager
```

Бинарники и юниты `awg`, `wg`, `amneziawg-go` при необходимости удалите отдельно (`/usr/bin/awg`, `/usr/bin/awg-quick`, `/usr/local/bin/wg`, `/usr/local/bin/amneziawg-go`, `/etc/systemd/system/awg-quick@.service`, `/etc/systemd/system/awg-quick.target`); исходный AWG-конфиг при установке через `--awg-conf` остаётся в указанном вами файле.

Перед откатом при необходимости сохраните текущие конфиги, чтобы не потерять рабочий вариант.
