#!/bin/bash
# /usr/local/sbin/nat-ssir.sh
# Routage et NAT du routeur SSIR G1 (lancé au démarrage par nat-ssir.service)
set -e
WAN=enp0s3   # rôle de eth1 (côté salle / Livebox)
LAN=br0      # pont LAN SSIR

# Routage IPv4 entre interfaces
sysctl -w net.ipv4.ip_forward=1

# Transit LAN -> salle autorisé, retour uniquement pour les connexions établies.
# "-C ... ||" : la règle n'est ajoutée que si elle n'existe pas déjà (pas de doublon).
iptables -C FORWARD -i $LAN -o $WAN -m conntrack --ctstate NEW,ESTABLISHED,RELATED -j ACCEPT 2>/dev/null \
  || iptables -A FORWARD -i $LAN -o $WAN -m conntrack --ctstate NEW,ESTABLISHED,RELATED -j ACCEPT
iptables -C FORWARD -i $WAN -o $LAN -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT 2>/dev/null \
  || iptables -A FORWARD -i $WAN -o $LAN -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT

# Masquage d'adresse (NAT) : le LAN sort avec l'adresse de enp0s3
iptables -t nat -C POSTROUTING -o $WAN -j MASQUERADE 2>/dev/null \
  || iptables -t nat -A POSTROUTING -o $WAN -j MASQUERADE
