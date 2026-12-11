#!/usr/bin/env bash
# test_connexion.sh - Met en évidence, étape par étape, la connexion d'un poste du LAN à Internet.
# À lancer sur le poste client (client-ssir).
#
# Utilisation :
#   bash test_connexion.sh                     # valeurs par défaut du TP
#   bash test_connexion.sh -o resultat.txt     # enregistre aussi la sortie dans un fichier
#
# Étapes testées (de la plus proche à la plus lointaine) :
#   1. passerelle du LAN (routeur br0)         -> LAN / DHCP
#   2. passerelle de la salle (Livebox)        -> routage IP + NAT du routeur
#   3. adresse IP publique (8.8.8.8)           -> sortie vers Internet
#   4. résolution DNS via dnsmasq              -> DNS
#   5. nom Internet (deb.debian.org)           -> DNS + NAT ensemble

PASSERELLE_LAN="192.168.51.1"
PASSERELLE_SALLE="192.168.1.1"
IP_INTERNET="8.8.8.8"
NOM_INTERNET="deb.debian.org"
SORTIE=""

while [ $# -gt 0 ]; do
  case "$1" in
    -o) SORTIE="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Option inconnue : $1" >&2; exit 1 ;;
  esac
done

# Duplique toute la sortie dans un fichier si -o est utilisé
if [ -n "$SORTIE" ]; then
  exec > >(tee "$SORTIE") 2>&1
fi

VERT="\033[32m"; ROUGE="\033[31m"; RAZ="\033[0m"
[ -t 1 ] || { VERT=""; ROUGE=""; RAZ=""; }

ok()    { printf "  ${VERT}[ OK ]${RAZ}   %s\n" "$1"; }
echec() { printf "  ${ROUGE}[ECHEC]${RAZ}  %s\n" "$1"; }

declare -A R

test_ping() {   # $1 = clé, $2 = libellé, $3 = cible
  if ping -c 2 -W 2 "$3" >/dev/null 2>&1; then
    ok "$2 ($3)"; R[$1]=1
  else
    echec "$2 ($3)"; R[$1]=0
  fi
}

echo "=== Test de connexion - $(hostname) - $(date '+%Y-%m-%d %H:%M:%S') ==="
echo
echo "--- Configuration reçue par DHCP ---"
ip -br -4 addr show | grep -v '^lo'
ip route | sed 's/^/  /'
echo "  Serveurs DNS : $(awk '/^nameserver/ {printf "%s ", $2}' /etc/resolv.conf)"
echo

echo "--- Tests ---"
test_ping lan   "1. Passerelle du LAN (routeur)" "$PASSERELLE_LAN"
test_ping salle "2. Passerelle de la salle (Livebox)" "$PASSERELLE_SALLE"
test_ping ip    "3. Adresse Internet" "$IP_INTERNET"

if RES=$(getent hosts "$NOM_INTERNET"); then
  ok "4. Résolution DNS de $NOM_INTERNET -> $(echo "$RES" | awk '{print $1}' | head -n1)"; R[dns]=1
else
  echec "4. Résolution DNS de $NOM_INTERNET"; R[dns]=0
fi

test_ping nom   "5. Nom Internet (DNS + NAT)" "$NOM_INTERNET"
echo

echo "--- Diagnostic ---"
if [ "${R[lan]}" -eq 0 ]; then
  echo "  Le routeur n'est pas joignable : vérifier le LAN (réseau interne lan-ssir), br0 et le bail DHCP."
elif [ "${R[salle]}" -eq 0 ]; then
  echo "  Le LAN fonctionne mais rien ne sort : vérifier ip_forward, les règles FORWARD et le MASQUERADE du routeur."
elif [ "${R[ip]}" -eq 0 ]; then
  echo "  La salle est joignable mais pas Internet : vérifier la connexion de la Livebox."
elif [ "${R[dns]}" -eq 0 ]; then
  echo "  Internet répond par adresse IP mais pas par nom : vérifier dnsmasq (port 53 sur br0, serveurs amont)."
elif [ "${R[nom]}" -eq 0 ]; then
  echo "  Le nom est résolu mais l'hôte ne répond pas au ping : vérifier le filtrage ICMP en amont."
else
  echo "  Toutes les étapes réussissent : DHCP, routage, NAT et DNS fonctionnent."
fi
