# nov/29/2026 15:22:47 by RouterOS 6.49.23
# software id = 
#
#
#
/interface vlan
add interface=ether2 name=Admin vlan-id=3
add interface=ether2 name=Client vlan-id=2
add interface=ether2 name=Server vlan-id=4
/interface wireless security-profiles
set [ find default=yes ] supplicant-identity=MikroTik
/ip pool
add name=dhcp_pool0 ranges=192.168.21.2-192.168.21.6
add name=dhcp_pool1 ranges=192.168.21.10-192.168.21.14
/ip dhcp-server
add address-pool=dhcp_pool0 disabled=no interface=Admin name=dhcp1
add address-pool=dhcp_pool1 disabled=no interface=Client name=dhcp2
/ip address
add address=192.168.21.1/29 comment=Gateaway-Vlan-Admin interface=Admin network=\
    192.168.21.0
add address=192.168.21.9/29 comment=Gateaway-Vlan-Client interface=Client network=\
    192.168.21.8
add address=192.168.21.17/29 comment=Gateaway-Vlan-Server interface=Server network=\
    192.168.21.16
/ip dhcp-client
add disabled=no interface=ether1
/ip dhcp-server network
add address=192.168.21.0/29 dns-server=192.168.21.21 gateway=192.168.21.1
add address=192.168.21.8/29 dns-server=192.168.21.21 gateway=192.168.21.9
/ip firewall filter
add action=accept chain=forward connection-state=established,related
add action=drop chain=input comment="Blokir Akses Router dari Client" \
    dst-port=22,23,80,443,8291 protocol=tcp src-address=192.168.21.8/29
add action=drop chain=forward comment="Blokir Client ke Admin" dst-address=\
    192.168.21.0/29 src-address=192.168.21.8/29
add action=accept chain=forward comment="Akses Layanan Server dari Client" \
    dst-address=192.168.21.16/29 dst-port=80,443 protocol=tcp src-address=\
    192.168.21.8/29
add action=accept chain=forward dst-address=192.168.21.16/29 dst-port=53 \
    protocol=udp src-address=192.168.21.8/29
add action=drop chain=forward comment="Blokir Client ke Server" dst-address=\
    192.168.21.16/29 protocol=tcp src-address=192.168.21.8/29
add action=drop chain=forward comment="Blokir Koneksi Baru dari Server" \
    connection-state=new in-interface=Server out-interface=all-vlan \
    src-address=192.168.21.21
/ip firewall nat
add action=masquerade chain=srcnat out-interface=ether1
