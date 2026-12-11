# TP5 - Routeur DHCP/DNS et point d'accès Wi-Fi (box réseau)

**Auteur :** Youcef Yousfi - STRI 5A, UPSSITECH
**Enseignant :** Fabrice Crasnier
**UE :** Sécurité des systèmes et des composants

## Sommaire

1. [Objectif](#1-objectif)
2. [Adaptation de l'environnement](#2-adaptation-de-lenvironnement)
3. [Architecture et plan d'adressage](#3-architecture-et-plan-dadressage)
4. [Choix techniques](#4-choix-techniques)
5. [Mise en œuvre](#5-mise-en-œuvre)
6. [Tests et preuves](#6-tests-et-preuves)
7. [Problèmes rencontrés](#7-problèmes-rencontrés)
8. [Point d'accès Wi-Fi (hostapd)](#8-point-daccès-wi-fi-hostapd)
9. [Remarques de sécurité](#9-remarques-de-sécurité)
10. [Contenu du dépôt](#10-contenu-du-dépôt)

---

## 1. Objectif

Concevoir une « box » réseau assurant :

- le **routage IP** entre un LAN privé (LAN SSIR G1) et le réseau de la salle ;
- la **traduction d'adresses (NAT)** pour donner accès à Internet aux machines du LAN ;
- les services **DHCP et DNS** du LAN avec dnsmasq ;
- un **pont réseau br0** géré par NetworkManager, prévu pour regrouper le port filaire et le point d'accès Wi-Fi ;
- la **persistance** de l'ensemble après redémarrage.

### Note pédagogique : intérêt et limites de la virtualisation

En l'absence de Raspberry Pi, le TP a été réalisé sur des machines virtuelles. La forme change, mais pas les objectifs : configurer un routeur Linux de bout en bout (NetworkManager, pont réseau, dnsmasq, routage, NAT, persistance avec systemd) et diagnostiquer chaque étape de la connexion.

La virtualisation a aussi permis d'aborder l'isolation d'un réseau, le retour arrière par instantanés, le clonage d'une machine avec régénération de son identité (clés SSH, machine-id) et l'administration à distance par clé SSH.

En revanche, la couche physique n'est pas couverte : câblage, contraintes du matériel embarqué et surtout point d'accès Wi-Fi (radio, hostapd). Le passage sur Raspberry Pi donnerait au TP sa dimension réaliste ; la configuration Wi-Fi est prête pour cette étape.

## 2. Adaptation de l'environnement

Aucun Raspberry Pi ni câblage n'étant disponible, le TP a été réalisé avec des **machines virtuelles VirtualBox** sur un PC Windows 11 Professionnel (32 Go de RAM). Les services, fichiers de configuration et commandes sont ceux de l'énoncé ; seuls le matériel et les noms d'interfaces changent.

| Élément de l'énoncé | Élément utilisé | Remarque |
|---|---|---|
| Raspberry Pi routeur (Raspberry Pi OS) | VM `rt-ssir`, Debian 13 « Trixie » | 1 Go RAM, sans interface graphique |
| Carte SD préparée | VM modèle `debian-base`, clonée | Clone intégral avec nouvelles adresses MAC, clés SSH et machine-id régénérées |
| Réseau de la salle 192.168.100.0/24 | LAN de la Livebox 192.168.1.0/24 | Passerelle 192.168.1.1 |
| `eth1` (côté salle) | `enp0s3`, carte VirtualBox en **accès par pont** sur la carte RJ45 du PC | Adresse obtenue par la Livebox : 192.168.1.27 |
| `eth0` (côté LAN) | `enp0s8`, carte VirtualBox en **réseau interne** `lan-ssir` | Port du pont br0 |
| Switch et câbles du LAN SSIR | Réseau interne VirtualBox `lan-ssir` | Isolé du réseau de la Livebox |
| PC étudiant du LAN | VM `client-ssir`, Debian 13 | Bail DHCP statique 192.168.51.50 |
| PC d'administration | Ubuntu sous WSL2 sur le PC hôte | Connexion SSH par clé publique |
| `wlan0` + hostapd | Non disponible en virtuel | Configuration préparée, voir [section 8](#8-point-daccès-wi-fi-hostapd) |

## 3. Architecture et plan d'adressage

### Schéma réseau

```mermaid
flowchart TB
    WEB["Internet<br/>8.8.8.8 - deb.debian.org"]

    subgraph SALLE["Réseau « salle » simulé : LAN Livebox 192.168.1.0/24"]
        direction LR
        BOX["Livebox<br/>192.168.1.1<br/>passerelle de la salle"]
        PC["PC Windows 11 hôte<br/>Ethernet 2 : 192.168.1.25<br/>WSL : poste d'administration"]
    end

    subgraph RT["rt-ssir - Debian 13 - rôle du Raspberry Pi (VM VirtualBox)"]
        WAN["enp0s3 - rôle eth1<br/>192.168.1.27/24 - accès par pont"]
        SVC["ip_forward + iptables<br/>FORWARD et MASQUERADE"]
        BR["br0 - 192.168.51.1/24<br/>dnsmasq DHCP et DNS"]
        subgraph PORTS["Ports du pont br0"]
            direction LR
            LANIF["enp0s8 - rôle eth0"]
            WLAN["wlan0 + hostapd<br/>prévu, non déployé"]
        end
    end

    subgraph LAN["LAN SSIR G1 192.168.51.0/24 - réseau interne lan-ssir"]
        CLI["client-ssir - Debian 13<br/>enp0s3 : 192.168.51.50<br/>bail statique"]
    end

    WEB --- BOX
    BOX ---|"RJ45"| PC
    BOX ---|"pont Realtek USB GbE"| WAN
    PC -.->|"SSH par clé"| WAN
    WAN --- SVC --- BR
    BR --- LANIF
    BR -.- WLAN
    LANIF ---|"lan-ssir"| CLI
```

### Plan d'adressage

| Équipement | Interface | Adresse | Obtention |
|---|---|---|---|
| Livebox | LAN | 192.168.1.1/24 | Fixe |
| PC hôte | Ethernet 2 | 192.168.1.25/24 | DHCP Livebox |
| rt-ssir | enp0s3 (rôle eth1) | 192.168.1.27/24 | DHCP Livebox |
| rt-ssir | br0 (enp0s8 + futur wlan0) | 192.168.51.1/24 | Statique (NetworkManager) |
| client-ssir | enp0s3 | 192.168.51.50/24 | Bail statique dnsmasq |
| Clients dynamiques | - | 192.168.51.100 à 192.168.51.150 | Plage DHCP, bail 4 h |

### Flux : obtention d'adresse puis accès à Internet

```mermaid
sequenceDiagram
    participant C as client-ssir 192.168.51.50
    participant R as rt-ssir br0 192.168.51.1 et enp0s3 192.168.1.27
    participant B as Livebox 192.168.1.1
    participant I as Internet

    C->>R: DHCPDISCOVER (diffusion sur lan-ssir)
    R-->>C: DHCPOFFER 192.168.51.50
    C->>R: DHCPREQUEST
    R-->>C: DHCPACK, passerelle et DNS = 192.168.51.1

    C->>R: DNS : deb.debian.org ?
    R->>B: requête vers les serveurs amont 1.1.1.1 et 8.8.8.8
    B->>I: requête DNS
    I-->>B: réponse
    B-->>R: réponse
    R-->>C: adresse IP de deb.debian.org

    C->>R: ICMP source 192.168.51.50
    Note over R: FORWARD br0 vers enp0s3 autorisé<br/>MASQUERADE : source remplacée par 192.168.1.27
    R->>B: ICMP source 192.168.1.27
    B->>I: NAT de la Livebox
    I-->>B: réponse
    B-->>R: réponse vers 192.168.1.27
    Note over R: conntrack : retour vers 192.168.51.50
    R-->>C: réponse ICMP
```

## 4. Choix techniques

| Choix | Justification |
|---|---|
| **Debian 13 en VM** | Même base Debian que Raspberry Pi OS ; mêmes paquets (dnsmasq, NetworkManager, iptables, hostapd). |
| **Carte WAN en accès par pont, sur la carte RJ45** | La VM est vue par la Livebox comme une vraie machine du réseau « salle », avec sa propre adresse MAC. Le Wi-Fi a été écarté car VirtualBox réécrit les adresses MAC en pont Wi-Fi. |
| **LAN en réseau interne VirtualBox** | Réseau isolé, équivalent d'un switch dédié : le DHCP de dnsmasq ne peut pas perturber celui de la Livebox. |
| **NetworkManager (nmcli)** pour WAN et br0 | Outil imposé par l'énoncé. `ifupdown` a été désactivé pour `enp0s3` afin qu'un seul outil gère les interfaces. |
| **Pont br0** même avec un seul port | Prépare l'ajout de `wlan0` par hostapd (`bridge=br0`) : clients filaires et Wi-Fi dans le même réseau de niveau 2. STP désactivé (pas de boucle possible). |
| **dnsmasq lié à br0 uniquement** (`interface=br0`, `bind-interfaces`) | Aucun service DHCP/DNS exposé côté salle ; évite tout conflit DHCP avec la Livebox. |
| **`dhcp-authoritative`** | Réattribution immédiate des baux sur un réseau où dnsmasq est le seul serveur DHCP. |
| **Bail statique** pour client-ssir | Adresse prévisible (192.168.51.50) pour les tests et pour le TP6. |
| **Serveurs DNS amont fixes** (`no-resolv`, 1.1.1.1 et 8.8.8.8) | Configuration indépendante du contenu de `/etc/resolv.conf`. |
| **Domaine local `ssir.lan`** (`domain`, `local`, `expand-hosts`) | Résolution des noms du LAN (ex. `client-ssir.ssir.lan`) sans les envoyer à Internet. |
| **NAT par iptables MASQUERADE** | Adresse WAN obtenue par DHCP : MASQUERADE suit automatiquement l'adresse de `enp0s3`. |
| **FORWARD avec suivi d'état** | Le LAN peut ouvrir des connexions vers l'extérieur ; seuls les retours de connexions établies entrent dans le LAN. |
| **Persistance par script + service systemd** | Méthode demandée par l'énoncé ; le script vérifie l'existence de chaque règle (`iptables -C`) avant de l'ajouter, ce qui évite les doublons. |
| **`ip_forward` dans `/etc/sysctl.d/99-router.conf`** | Activation du routage conservée au redémarrage, indépendamment du script. |
| **Override systemd de dnsmasq** | Garantit que dnsmasq démarre après NetworkManager et la création de br0. |
| **SSH par clé publique** depuis WSL | Administration sans mot de passe ; prérequis du TP7. |

## 5. Mise en œuvre

Les fichiers complets se trouvent dans le dossier [`configs/`](configs/).

### 5.1 Machines virtuelles

1. Installation de Debian 13 « netinst » dans la VM `debian-base` : 1 Go RAM, 10 Go de disque, carte 1 en accès par pont sur la carte RJ45 ; logiciels : serveur SSH et utilitaires usuels uniquement ; compte root désactivé, utilisateur `ssir` dans le groupe `sudo`.
2. Clonage intégral en `rt-ssir` et `client-ssir` avec génération de nouvelles adresses MAC.
3. Dans chaque clone : changement du nom d'hôte, régénération des clés SSH et du `machine-id`.

```bash
sudo hostnamectl set-hostname rt-ssir
sudo sed -i 's/debian-base/rt-ssir/' /etc/hosts
sudo rm /etc/ssh/ssh_host_* && sudo dpkg-reconfigure openssh-server
sudo truncate -s 0 /etc/machine-id && sudo rm -f /var/lib/dbus/machine-id && sudo systemd-machine-id-setup
```

4. Réseau VirtualBox : `rt-ssir` carte 1 en pont (WAN), carte 2 en réseau interne `lan-ssir` (mode promiscuité « Allouer tout ») ; `client-ssir` carte 1 en réseau interne `lan-ssir`.

### 5.2 Accès SSH par clé

Depuis WSL :

```bash
ssh-keygen -t rsa -b 4096
ssh-copy-id ssir@192.168.1.27
ssh ssir@192.168.1.27        # connexion sans mot de passe
```

### 5.3 Paquets

```bash
sudo apt install -y network-manager dnsmasq iptables tcpdump bind9-dnsutils
```

### 5.4 NetworkManager et pont br0

Les lignes `enp0s3` de [`/etc/network/interfaces`](configs/network/interfaces) sont commentées pour confier l'interface à NetworkManager. Les connexions sont ensuite créées avec [`connexions_nmcli.sh`](configs/networkmanager/connexions_nmcli.sh) :

```bash
sudo nmcli connection modify "Connexion filaire 1" connection.id wan-eth1 \
  connection.interface-name enp0s3 ipv6.method ignore
sudo nmcli connection delete "Connexion filaire 2"
sudo nmcli connection add type bridge ifname br0 con-name br0 \
  ipv4.method manual ipv4.addresses 192.168.51.1/24 ipv6.method ignore bridge.stp no
sudo nmcli connection add type ethernet ifname enp0s8 slave-type bridge \
  master br0 con-name br0-eth0
sudo nmcli connection up br0
sudo nmcli connection up br0-eth0
```

### 5.5 dnsmasq

Fichier [`/etc/dnsmasq.d/ssir-g1.conf`](configs/dnsmasq/ssir-g1.conf) :

```ini
interface=br0
bind-interfaces
domain-needed
bogus-priv
no-resolv
server=1.1.1.1
server=8.8.8.8
domain=ssir.lan
local=/ssir.lan/
expand-hosts
dhcp-authoritative
dhcp-range=192.168.51.100,192.168.51.150,255.255.255.0,4h
dhcp-option=option:router,192.168.51.1
dhcp-option=option:dns-server,192.168.51.1
dhcp-leasefile=/var/lib/misc/dnsmasq.leases
log-dhcp
dhcp-host=08:00:27:59:20:ac,client-ssir,192.168.51.50,infinite
```

```bash
sudo dnsmasq --test
sudo systemctl restart dnsmasq
sudo ss -lunp | grep dnsmasq
```

### 5.6 Routage et NAT

```bash
echo "net.ipv4.ip_forward=1" | sudo tee /etc/sysctl.d/99-router.conf
sudo sysctl -p /etc/sysctl.d/99-router.conf
sudo iptables -A FORWARD -i br0 -o enp0s3 -m conntrack --ctstate NEW,ESTABLISHED,RELATED -j ACCEPT
sudo iptables -A FORWARD -i enp0s3 -o br0 -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
sudo iptables -t nat -A POSTROUTING -o enp0s3 -j MASQUERADE
```

### 5.7 Persistance

Après redémarrage, `ip_forward` restait à 1 (fichier sysctl) mais **les règles iptables avaient disparu**. Elles sont désormais appliquées au démarrage par :

- le script [`/usr/local/sbin/nat-ssir.sh`](configs/systemd/nat-ssir.sh) ;
- le service [`/etc/systemd/system/nat-ssir.service`](configs/systemd/nat-ssir.service) (`Type=oneshot`, après `network-online.target`).

```bash
sudo chmod +x /usr/local/sbin/nat-ssir.sh
sudo systemctl daemon-reload
sudo systemctl enable --now nat-ssir.service
sudo systemctl enable NetworkManager-wait-online.service
```

### 5.8 Ordre de démarrage de dnsmasq

Override [`/etc/systemd/system/dnsmasq.service.d/override.conf`](configs/systemd/dnsmasq-override.conf) :

```ini
[Unit]
After=NetworkManager.service network-online.target
Wants=network-online.target
```

## 6. Tests et preuves

Les captures sont dans [`preuves/captures/`](preuves/captures/), les journaux dans [`preuves/journaux/`](preuves/journaux/). L'index détaillé est dans [`preuves/PREUVES.md`](preuves/PREUVES.md).

| # | Test | Commande | Résultat obtenu | Statut | Preuves |
|---|---|---|---|---|---|
| T0 | VM reliée à la Livebox par pont | `ip -br a` | `enp0s3` reçoit une adresse 192.168.1.x de la Livebox | ✅ | C01, J01 |
| T1 | Pont br0 actif | `nmcli device status`, `ip -br a`, `sudo bridge link` | `br0` 192.168.51.1/24, `enp0s8` port de br0 (`state forwarding`), `wan-eth1` sur enp0s3 | ✅ | J06 |
| T2 | dnsmasq valide et actif | `dnsmasq --test`, `systemctl status dnsmasq` | « vérification de syntaxe OK », `active (running)` | ✅ | J07 |
| T3 | dnsmasq limité au LAN | `ss -lunp \| grep dnsmasq` | Ports 53 et 67 sur 192.168.51.1 / br0 et en local uniquement, rien sur 192.168.1.27 | ✅ | J07 |
| T4 | Bail DHCP du client | `ip -br a` sur client, `dnsmasq.leases` sur routeur | `client-ssir` = 192.168.51.50, bail `0` (illimité), passerelle 192.168.51.1 reçue par DHCP | ✅ | C04, J08 |
| T5 | Situation avant NAT | `ping` depuis le client | 192.168.51.1 répond ; 192.168.1.1 et 8.8.8.8 ne répondent pas | ✅ attendu | C04 |
| T6 | Routage et NAT | `ping` depuis le client, `iptables -t nat -L -n -v` | 192.168.1.1 répond avec `ttl=63` (un routeur traversé), 8.8.8.8 répond, compteur MASQUERADE de 0 à 13 paquets | ✅ | C07, J09, J10 |
| T7 | DNS + NAT | `ping deb.debian.org` depuis le client | Nom résolu par dnsmasq, hôte joignable | ✅ | C07 |
| T8 | Perte au redémarrage (sans persistance) | `reboot` puis `iptables -t nat -L` | `ip_forward` = 1 mais chaîne POSTROUTING vide ; client privé d'Internet | ✅ constaté | J11, C09 |
| T9 | Persistance | `reboot` puis `systemctl status nat-ssir dnsmasq` | `nat-ssir` active (exited), `dnsmasq` active (running), MASQUERADE présent, client à nouveau sur Internet | ✅ | J12, J13, C12 |
| T10 | Ordre de démarrage | `systemctl cat dnsmasq` | Bloc `override.conf` pris en compte, dnsmasq actif | ✅ | J14 |
| T11 | Test complet automatisé | [`test_connexion.sh`](scripts/test_connexion.sh) sur le client | À exécuter | ⏳ | à produire |
| T12 | Wi-Fi hostapd | - | Non réalisable en virtuel | ⚠️ voir section 8 | - |

Les références C (captures) et J (journaux) renvoient à [`preuves/PREUVES.md`](preuves/PREUVES.md).

### Scripts réalisés

| Script | Rôle | Où le lancer |
|---|---|---|
| [`voisinage_ip_mac.sh`](scripts/voisinage_ip_mac.sh) | Liste IP / MAC des voisins (ARP/NDP), filtre par MAC, tri par IP ou MAC, IPv4/IPv6, balayage optionnel | Linux (routeur ou client) |
| [`voisinage_ip_mac.ps1`](scripts/voisinage_ip_mac.ps1) | Même rôle sous Windows (`Get-NetNeighbor`) ; permet de retrouver l'adresse du routeur à partir de sa MAC | PowerShell sur le PC hôte |
| [`test_connexion.sh`](scripts/test_connexion.sh) | Met en évidence chaque étape de l'accès à Internet et indique la cause probable d'un échec | client-ssir |
| [`collecte_preuves.sh`](scripts/collecte_preuves.sh) | Rassemble journaux et configurations du routeur dans une archive | rt-ssir |
| [`nat-ssir.sh`](configs/systemd/nat-ssir.sh) | Routage et NAT au démarrage | rt-ssir (via systemd) |

Exemple d'utilisation de `voisinage_ip_mac.ps1` pour retrouver le routeur (MAC de `enp0s3` : `08:00:27:b1:c4:69`) :

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\voisinage_ip_mac.ps1 -Interface "Ethernet 2" -Mac 08-00-27-B1-C4-69 -Scan
```

## 7. Problèmes rencontrés

| Problème | Cause | Solution |
|---|---|---|
| Installation Debian lancée en synthèse vocale | Le menu de démarrage de l'ISO lance ce mode après environ 30 s sans choix | Redémarrage de la VM et sélection rapide de « Graphical install » |
| NetworkManager ne pouvait pas gérer `enp0s3` | L'interface était encore déclarée dans `/etc/network/interfaces` (dont une ligne `inet6`) | Toutes les lignes `enp0s3` commentées, puis redémarrage |
| Caractère parasite dans `/etc/network/interfaces` | Saisie accidentelle dans l'éditeur vi | Ligne supprimée avec `sed`, contenu vérifié avec `cat` |
| Connexions automatiques « Connexion filaire 1 et 2 » | Créées par NetworkManager au premier démarrage | La première renommée en `wan-eth1` (sans couper SSH), la seconde supprimée car `enp0s8` appartient à br0 |
| `client-ssir` en 169.254.x.x | Aucun serveur DHCP sur `lan-ssir` avant l'installation de dnsmasq | Normal à ce stade ; adresse 192.168.51.50 obtenue après configuration |
| Client sur un autre réseau interne | Nom par défaut `intnet` dans VirtualBox | Nom corrigé en `lan-ssir` sur les deux VM |
| `bridge : commande introuvable` | Commande située dans `/usr/sbin`, absent du PATH utilisateur | `sudo bridge link` |
| Pas d'Internet sur le client avant NAT | ip_forward et MASQUERADE absents ; la Livebox ne connaît pas 192.168.51.0/24 | Activation du routage et du NAT (section 5.6) |
| Règles NAT perdues au redémarrage | Les règles iptables sont stockées en mémoire | Script + service systemd (section 5.7) |
| Erreur « unknown interface br0 » décrite dans l'énoncé | dnsmasq peut démarrer avant la création de br0 | Non reproduite en VM grâce à `NetworkManager-wait-online` ; override appliqué par précaution (section 5.8) |

## 8. Point d'accès Wi-Fi (hostapd)

Le point d'accès n'a **pas pu être déployé** : une VM ne dispose pas de carte Wi-Fi, et le PC hôte ne peut pas prêter la sienne en mode point d'accès à une VM.

La configuration a été préparée dans [`configs/hostapd/hostapd.conf`](configs/hostapd/hostapd.conf) : WPA2-PSK, CCMP, canal 6, `bridge=br0`. Grâce à cette option, les clients Wi-Fi rejoindront le même réseau que les clients filaires et recevront une adresse de dnsmasq, sans autre modification.

Pour la mise en service sur matériel, il faudra en plus :

- exclure `wlan0` de NetworkManager (`/etc/NetworkManager/conf.d/20-wlan0-unmanaged.conf`, `unmanaged-devices=interface-name:wlan0`) pour éviter les associations / dissociations en boucle décrites dans l'énoncé ;
- démasquer et activer hostapd (`systemctl unmask hostapd`, `systemctl enable --now hostapd`).

Matériel disponible pour la suite : un Raspberry Pi **Model B+** (BCM2835, 512 Mo). Ce modèle n'a ni Wi-Fi intégré ni seconde carte Ethernet : une **clé USB Wi-Fi compatible avec le mode AP** sera nécessaire. Une alternative sans matériel consiste à simuler des cartes Wi-Fi avec le module noyau `mac80211_hwsim` dans la VM.

## 9. Remarques de sécurité

- **dnsmasq n'écoute que sur br0** : aucun service DHCP ou DNS n'est exposé côté salle.
- **`dhcp-authoritative`** est acceptable ici car dnsmasq est le seul serveur DHCP du LAN ; il serait dangereux sur un réseau partagé.
- **Le NAT n'est pas un pare-feu** : il masque les adresses du LAN, mais la politique des chaînes INPUT et FORWARD reste à `ACCEPT`. Le filtrage (matrice de flux, nftables) fait l'objet du TP7.
- **SSH** : authentification par clé fonctionnelle ; la désactivation de l'authentification par mot de passe sera vérifiée au TP7.
- **IPv6** : `enp0s3` reçoit encore une adresse IPv6 globale de la Livebox (annonces de routeur). À auditer au TP7.
- **Clé Wi-Fi** : la valeur réelle de `wpa_passphrase` n'est pas publiée.
- **Retour arrière** : instantané VirtualBox « TP5 OK » pris sur `rt-ssir` et `client-ssir`.

## 10. Contenu du dépôt

```text
.
├── README.md                          documentation technique (ce fichier)
├── configs/
│   ├── dnsmasq/ssir-g1.conf           DHCP et DNS du LAN
│   ├── hostapd/hostapd.conf           point d'accès Wi-Fi (préparé, non déployé)
│   ├── network/interfaces             ifupdown : enp0s3 laissé à NetworkManager
│   ├── networkmanager/connexions_nmcli.sh   création de wan-eth1, br0, br0-eth0
│   ├── sysctl/99-router.conf          routage IPv4 persistant
│   └── systemd/
│       ├── nat-ssir.sh                script routage + NAT
│       ├── nat-ssir.service           lancement au démarrage
│       └── dnsmasq-override.conf      ordre de démarrage de dnsmasq
├── scripts/
│   ├── voisinage_ip_mac.sh            voisins IP/MAC (Linux)
│   ├── voisinage_ip_mac.ps1           voisins IP/MAC (Windows)
│   ├── test_connexion.sh              test pas à pas de l'accès Internet
│   └── collecte_preuves.sh            collecte des journaux du routeur
└── preuves/
    ├── PREUVES.md                     index des preuves
    ├── captures/                      captures d'écran
    └── journaux/                      sorties de commandes
```
