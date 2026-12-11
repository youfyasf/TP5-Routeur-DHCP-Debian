#!/usr/bin/env bash
# voisinage_ip_mac.sh - Liste les voisins réseau (table ARP / NDP) : adresse IP <-> adresse MAC
# Sert à retrouver l'adresse IP d'une machine (ex. le routeur) à partir de son adresse MAC.
#
# Utilisation :
#   ./voisinage_ip_mac.sh                                  # mode interactif, IPv4, tri par IP
#   ./voisinage_ip_mac.sh -Interface eth0                  # interface précise, tri par IP
#   ./voisinage_ip_mac.sh -Interface eth0 -Sort mac        # tri par MAC
#   ./voisinage_ip_mac.sh -Interface eth0 -Family ipv6 -Sort mac
#   ./voisinage_ip_mac.sh -Interface eth0 -Mac 08:00:27:b1:c4:69 -Scan
#
# Options :
#   -Interface <nom>   interface à interroger (sinon choix interactif)
#   -Family ipv4|ipv6  famille d'adresses (défaut : ipv4)
#   -Sort ip|mac       critère de tri (défaut : ip)
#   -Mac <adresse>     n'affiche que la machine ayant cette adresse MAC
#   -Scan              ping de tout le sous-réseau /24 avant lecture (remplit la table ARP)
#   -h                 aide

set -u

IFACE=""
FAMILY="ipv4"
SORT="ip"
MAC=""
SCAN=0

usage() { sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
  case "$1" in
    -Interface|--interface|-i) IFACE="${2:-}"; shift 2 ;;
    -Family|--family|-f)       FAMILY="${2:-}"; shift 2 ;;
    -Sort|--sort|-s)           SORT="${2:-}"; shift 2 ;;
    -Mac|--mac|-m)             MAC="${2:-}"; shift 2 ;;
    -Scan|--scan)              SCAN=1; shift ;;
    -h|--help|-Help)           usage; exit 0 ;;
    *) echo "Option inconnue : $1" >&2; usage; exit 1 ;;
  esac
done

FAMILY=$(echo "$FAMILY" | tr '[:upper:]' '[:lower:]')
SORT=$(echo "$SORT" | tr '[:upper:]' '[:lower:]')
case "$FAMILY" in ipv4) FAM=-4 ;; ipv6) FAM=-6 ;; *) echo "Famille invalide : $FAMILY (ipv4 ou ipv6)" >&2; exit 1 ;; esac
case "$SORT" in ip|mac) ;; *) echo "Tri invalide : $SORT (ip ou mac)" >&2; exit 1 ;; esac
# Normalisation de la MAC recherchée : minuscules, séparateur ":"
MAC=$(echo "$MAC" | tr '[:upper:]' '[:lower:]' | tr '-' ':')

# Mode interactif : choix de l'interface
if [ -z "$IFACE" ]; then
  mapfile -t IFACES < <(ip -br link | awk '$1 != "lo" {sub(/@.*/, "", $1); print $1}')
  echo "Interfaces disponibles :"
  for i in "${!IFACES[@]}"; do
    printf "  [%d] %s\n" "$i" "${IFACES[$i]}"
  done
  read -r -p "Numéro de l'interface : " CHOIX
  IFACE="${IFACES[$CHOIX]:-}"
fi

if [ -z "$IFACE" ] || ! ip link show "$IFACE" >/dev/null 2>&1; then
  echo "Interface introuvable : '$IFACE'" >&2
  exit 1
fi

# Balayage optionnel du /24 pour remplir la table ARP
if [ "$SCAN" -eq 1 ]; then
  if [ "$FAMILY" = "ipv4" ]; then
    CIDR=$(ip -4 -o addr show dev "$IFACE" | awk '{print $4}' | head -n1)
    if [ -n "$CIDR" ]; then
      BASE=$(echo "$CIDR" | cut -d/ -f1 | cut -d. -f1-3)
      echo "Balayage de $BASE.1-254 sur $IFACE ..."
      for n in $(seq 1 254); do
        ping -c1 -W1 -I "$IFACE" "$BASE.$n" >/dev/null 2>&1 &
      done
      wait
    else
      echo "Pas d'adresse IPv4 sur $IFACE : balayage ignoré." >&2
    fi
  else
    echo "Balayage disponible uniquement en IPv4 : ignoré." >&2
  fi
fi

# Lecture de la table des voisins : "IP lladdr MAC ETAT"
RESULTATS=$(ip "$FAM" neigh show dev "$IFACE" | awk '
  { mac = ""
    for (i = 2; i <= NF; i++) if ($i == "lladdr") mac = $(i + 1)
    if (mac != "") print $1, mac, $NF }')

if [ -n "$MAC" ]; then
  RESULTATS=$(echo "$RESULTATS" | awk -v m="$MAC" 'tolower($2) == m')
fi

if [ "$SORT" = "mac" ]; then
  RESULTATS=$(echo "$RESULTATS" | sort -k2,2)
elif [ "$FAMILY" = "ipv4" ]; then
  RESULTATS=$(echo "$RESULTATS" | sort -t . -k1,1n -k2,2n -k3,3n -k4,4n)
else
  RESULTATS=$(echo "$RESULTATS" | sort -V)
fi

echo
echo "Voisins $FAMILY sur $IFACE (tri par $SORT)"
printf "%-40s %-19s %s\n" "ADRESSE IP" "ADRESSE MAC" "ETAT"
printf "%-40s %-19s %s\n" "----------" "-----------" "----"
if [ -n "$RESULTATS" ]; then
  echo "$RESULTATS" | while read -r ip mac etat; do
    printf "%-40s %-19s %s\n" "$ip" "$mac" "$etat"
  done
  echo
  echo "$(echo "$RESULTATS" | grep -c .) voisin(s) trouvé(s)."
else
  echo "(aucun voisin trouvé - essayez l'option -Scan)"
fi
