#!/usr/bin/env bash
# collecte_preuves.sh - Rassemble les journaux et configurations du routeur dans une archive.
# À lancer sur rt-ssir :  bash collecte_preuves.sh
# Produit : ~/preuves-rt-ssir-<date>.tar.gz

set -u
DATE=$(date +%Y%m%d-%H%M)
DOSSIER="$HOME/preuves-rt-ssir-$DATE"
mkdir -p "$DOSSIER/journaux" "$DOSSIER/configs"

# Exécute une commande et enregistre sa sortie (commande en tête de fichier)
capture() {   # $1 = fichier, reste = commande
  local f="$DOSSIER/journaux/$1"; shift
  { echo "\$ $*"; echo; "$@" 2>&1; } > "$f"
}

echo "Collecte des preuves dans $DOSSIER ..."

# Système et interfaces
capture 00_systeme.txt            bash -c 'hostnamectl; echo; uname -a; echo; date'
capture 01_interfaces.txt         ip -br -c=never addr
capture 02_routes.txt             ip route
capture 03_nmcli_connexions.txt   nmcli connection show
capture 04_nmcli_peripheriques.txt nmcli device status
capture 05_pont_br0.txt           sudo /usr/sbin/bridge link
capture 06_br0_detail.txt         nmcli connection show br0

# DHCP / DNS
capture 10_dnsmasq_test.txt       sudo dnsmasq --test
capture 11_dnsmasq_status.txt     systemctl status dnsmasq --no-pager -l
capture 12_dnsmasq_ecoute.txt     sudo ss -lntup
capture 13_dnsmasq_baux.txt       cat /var/lib/misc/dnsmasq.leases
capture 14_dnsmasq_journal.txt    sudo journalctl -u dnsmasq -b --no-pager
capture 15_dnsmasq_override.txt   systemctl cat dnsmasq
capture 16_dns_resolution.txt     bash -c 'dig +short @192.168.51.1 deb.debian.org; echo; dig +short @192.168.51.1 client-ssir.ssir.lan'

# Routage / NAT / persistance
capture 20_ip_forward.txt         sysctl net.ipv4.ip_forward
capture 21_iptables_regles.txt    sudo iptables -S
capture 22_iptables_nat.txt       sudo iptables -t nat -L -n -v
capture 23_iptables_forward.txt   sudo iptables -L FORWARD -n -v
capture 24_nat_ssir_status.txt    systemctl status nat-ssir --no-pager -l
capture 25_nat_ssir_journal.txt   sudo journalctl -u nat-ssir -b --no-pager
capture 26_services_actifs.txt    systemctl is-enabled dnsmasq nat-ssir NetworkManager NetworkManager-wait-online

# Copie des fichiers de configuration effectivement en place
for f in /etc/dnsmasq.d/ssir-g1.conf \
         /usr/local/sbin/nat-ssir.sh \
         /etc/systemd/system/nat-ssir.service \
         /etc/systemd/system/dnsmasq.service.d/override.conf \
         /etc/sysctl.d/99-router.conf \
         /etc/network/interfaces; do
  [ -f "$f" ] && sudo cp "$f" "$DOSSIER/configs/"
done
sudo cp /etc/NetworkManager/system-connections/*.nmconnection "$DOSSIER/configs/" 2>/dev/null
sudo chown -R "$USER:$USER" "$DOSSIER"

tar czf "$DOSSIER.tar.gz" -C "$HOME" "$(basename "$DOSSIER")"
echo "Archive créée : $DOSSIER.tar.gz"
