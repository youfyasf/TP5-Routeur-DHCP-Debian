#!/bin/bash
# Commandes NetworkManager utilisées sur rt-ssir pour créer le WAN et le pont br0.
# À exécuter une seule fois, après avoir commenté enp0s3 dans /etc/network/interfaces.

# 1. Côté salle : la connexion automatique "Connexion filaire 1" est renommée en wan-eth1
#    (modification à chaud, sans couper la session SSH)
sudo nmcli connection modify "Connexion filaire 1" connection.id wan-eth1 \
  connection.interface-name enp0s3 ipv6.method ignore

# 2. Suppression de la connexion automatique créée sur enp0s8 (elle doit appartenir à br0)
sudo nmcli connection delete "Connexion filaire 2"

# 3. Pont LAN br0 : passerelle 192.168.51.1/24, STP désactivé (un seul port)
sudo nmcli connection add type bridge ifname br0 con-name br0 \
  ipv4.method manual ipv4.addresses 192.168.51.1/24 ipv6.method ignore bridge.stp no

# 4. enp0s8 (rôle de eth0) devient un port du pont
sudo nmcli connection add type ethernet ifname enp0s8 slave-type bridge \
  master br0 con-name br0-eth0

# 5. Activation
sudo nmcli connection up br0
sudo nmcli connection up br0-eth0
