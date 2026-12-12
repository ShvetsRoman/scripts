# =============================================================================
# Шаблон профілю MikroTik Manager
#
# Як додати новий роутер:
#   1. cp -r templates/router routers/<ім'я>
#   2. відредагуйте meta, expect.conf і параметри нижче;
#   3. ./setup.sh --list
#   4. ./setup.sh --name <ім'я> --dry-run
#
# Це скелет, а не готова конфігурація: доповніть розділи під пристрій.
# =============================================================================

# --- Параметри підключення setup.sh ---
:global routerHost "192.168.88.1"
:global routerUser "admin"
:global routerPassword ""            # порожньо + --key, або пароль для sshpass
:global routerSshPort 22
:global routerWinboxPort 8291
:global configFile "config.rsc"

# --- Адміністратор, якого створює сама конфігурація ---
:global adminUser "admin"
:global adminPassword "ЗАМІНІТЬ_ПАРОЛЬ_АДМІНА"
:global routerIdentity "mikrotik"
:global rosVersion "7.20"

# --- Мережа ---
:global wanInterface "ether1"
:global bridgeName "bridge-lan"
:global lanPorts {"ether2";"ether3";"ether4"}
:global trunkPort ""
:global netLan "192.168.88.0/24"
:global ipLan "192.168.88.1/24"
:global gwLan "192.168.88.1"
:global poolLan "192.168.88.100-192.168.88.199"
:global dnsUpstream "1.1.1.1,9.9.9.9"

# --- Функції (типово вимкнені) ---
:global enableGuest false
:global enableIot false
# QoS Guest: додається у профілі, де є Guest-мережа (netGuest).
:global enableGuestLimit false
:global guestLimitUpload "10M"
:global guestLimitDownload "10M"
:global enableWifi2Ghz false
:global enableWifi5Ghz false
:global enableBruteforce false
:global bfPorts "22,8291"
:global enableIPv6 false
:global enableMdns false
:global enableWanSsh false
:global enableWanWinbox false
:global wanAdminAddresses ""
:global wgEndpointMode "disabled"
:global wgPort 13231
:global wgEndpointIp ""
:global wgAddr "10.10.100.1/24"
:global wgNet "10.10.100.0/24"
:global wgPeerAddr "10.10.100.2/32"
:global wgPeerKey "ЗАМІНІТЬ_КЛЮЧ_WG"
:global enableWgSsh true
:global enableWgWinbox true

# =============================================================================
# Конфігурація RouterOS
# =============================================================================

/interface bridge add name=$bridgeName
:foreach port in=$lanPorts do={
    /interface bridge port add bridge=$bridgeName interface=$port
}
/ip address add address=$ipLan interface=$bridgeName

/system identity set name=$routerIdentity

# Додайте сюди firewall, DHCP, NAT, Wi-Fi, WireGuard тощо.
# Важливо: firewall має стояти ДО /ip dhcp-client на WAN.
