# Index des preuves - TP5

Toutes les preuves ont été produites pendant la réalisation du TP, le 11 décembre 2026, sur les VM `rt-ssir` (routeur) et `client-ssir` (poste du LAN), administrées depuis WSL sur le PC hôte.

- [`captures/`](captures/) : captures d'écran (VirtualBox, consoles des VM) ;
- [`journaux/`](journaux/) : sorties de commandes copiées depuis les terminaux SSH et PowerShell.

## Correspondance avec les livrables demandés

| Livrable demandé | Preuves |
|---|---|
| Fichiers de configuration | [`../configs/`](../configs/) |
| Scripts réalisés | [`../scripts/`](../scripts/) et [`../configs/systemd/nat-ssir.sh`](../configs/systemd/nat-ssir.sh) |
| Service DHCP | J07, J08, C02, C04 |
| Service DNS | J07, C07 (résolution de `deb.debian.org` par dnsmasq) |
| Routage | J09, C07 (`ttl=63` vers la Livebox : un routeur traversé) |
| Accès à Internet (NAT) | J09, J10, C04 (avant), C07 (après) |
| Persistance des configurations | J11, C09 (perte sans persistance), J12, J13, C12 (après persistance), J14 |
| Wi-Fi | Non réalisable en environnement virtuel : configuration préparée, voir README section 8 |

## Captures d'écran

| Réf. | Fichier | Contenu | Étape |
|---|---|---|---|
| C00a | [`00a_vm_creation_materiel.png`](captures/00a_vm_creation_materiel.png) | Création de la VM : 1024 Mo, 1 processeur, 10 Gio | 1 |
| C00b | [`00b_vm_creation_recapitulatif.png`](captures/00b_vm_creation_recapitulatif.png) | Récapitulatif : Debian 13 Trixie 64 bits, installation non assistée désactivée | 1 |
| C00c | [`00c_installation_debian_terminee.png`](captures/00c_installation_debian_terminee.png) | Fin de l'installation de Debian 13 | 1 |
| C01 | [`01_vm_pont_livebox.png`](captures/01_vm_pont_livebox.png) | `ip -br a` : `enp0s3` reçoit 192.168.1.26 de la Livebox, l'accès par pont fonctionne | 1 |
| C02 | [`02_client_reseau_interne_lan-ssir.png`](captures/02_client_reseau_interne_lan-ssir.png) | `client-ssir` : carte en réseau interne `lan-ssir`, MAC 08:00:27:59:20:AC | 2 |
| C04 | [`04_client_avant_nat.png`](captures/04_client_avant_nat.png) | Client : 192.168.51.50, route par défaut 192.168.51.1 reçue par DHCP ; ping du routeur OK ; ping de la Livebox et de 8.8.8.8 en échec | 7 |
| C07 | [`07_client_apres_nat.png`](captures/07_client_apres_nat.png) | Client : ping 192.168.1.1 (`ttl=63`), 8.8.8.8 et `deb.debian.org` réussis | 8 |
| C09 | [`09_client_echec_apres_reboot_sans_persistance.png`](captures/09_client_echec_apres_reboot_sans_persistance.png) | Client : ping 8.8.8.8 en échec après redémarrage du routeur, avant la persistance | 9.1 |
| C12 | [`12_client_internet_apres_reboot.png`](captures/12_client_internet_apres_reboot.png) | Client : ping 8.8.8.8 réussi après redémarrage du routeur, avec la persistance | 9.4 |
| C16a | [`16a_instantane_rt-ssir.png`](captures/16a_instantane_rt-ssir.png) | Instantané VirtualBox de `rt-ssir`, description « TP5 OK » | Fin |
| C16b | [`16b_instantane_client-ssir.png`](captures/16b_instantane_client-ssir.png) | Instantané VirtualBox de `client-ssir`, description « TP5 OK » | Fin |

## Journaux (sorties de commandes)

| Réf. | Fichier | Contenu | Étape |
|---|---|---|---|
| J01 | [`01_powershell_carte_ethernet.txt`](journaux/01_powershell_carte_ethernet.txt) | Carte RJ45 « Ethernet 2 » (Realtek USB GbE), 192.168.1.25, passerelle 192.168.1.1 | 0 |
| J02 | [`02_debian_base_mise_a_jour.txt`](journaux/02_debian_base_mise_a_jour.txt) | Mise à jour de la VM modèle avant clonage | 1 |
| J03 | [`03_identite_clone_rt-ssir.txt`](journaux/03_identite_clone_rt-ssir.txt) | Nom d'hôte, clés SSH et machine-id régénérés sur le clone | 2 |
| J04 | [`04_ssh_cle_publique.txt`](journaux/04_ssh_cle_publique.txt) | Génération de la clé, `ssh-copy-id`, connexion sans mot de passe | 3 |
| J05 | [`05_networkmanager_connexions_initiales.txt`](journaux/05_networkmanager_connexions_initiales.txt) | `/etc/network/interfaces` final et connexions créées automatiquement par NetworkManager | 5 |
| J06 | [`06_pont_br0_nmcli.txt`](journaux/06_pont_br0_nmcli.txt) | Création de `wan-eth1`, `br0`, `br0-eth0` ; `nmcli`, `ip -br a`, `bridge link` | 5 |
| J07 | [`07_dnsmasq_test_status_ecoute.txt`](journaux/07_dnsmasq_test_status_ecoute.txt) | `dnsmasq --test`, `systemctl status`, `ss -lunp` : écoute limitée à br0 | 6 |
| J08 | [`08_dnsmasq_bail_client.txt`](journaux/08_dnsmasq_bail_client.txt) | Bail illimité 192.168.51.50 attribué à `client-ssir` | 7 |
| J09 | [`09_nat_activation.txt`](journaux/09_nat_activation.txt) | `ip_forward` = 1, règles FORWARD, MASQUERADE (compteur à 0) | 8 |
| J10 | [`10_nat_compteur_apres_trafic_client.txt`](journaux/10_nat_compteur_apres_trafic_client.txt) | Compteur MASQUERADE à 13 paquets après le trafic du client | 8 |
| J11 | [`11_reboot_regles_nat_perdues.txt`](journaux/11_reboot_regles_nat_perdues.txt) | Après redémarrage sans persistance : `ip_forward` = 1 mais POSTROUTING vide | 9.1 |
| J12 | [`12_service_nat_ssir.txt`](journaux/12_service_nat_ssir.txt) | Activation de `nat-ssir.service` : active (exited), MASQUERADE de retour | 9.2-9.3 |
| J13 | [`13_reboot_persistance_ok.txt`](journaux/13_reboot_persistance_ok.txt) | Après redémarrage : `nat-ssir` et `dnsmasq` actifs, MASQUERADE présent, br0 192.168.51.1 | 9.4 |
| J14 | [`14_dnsmasq_override.txt`](journaux/14_dnsmasq_override.txt) | Override systemd de dnsmasq pris en compte, service actif | 10 |

## Preuves complémentaires à produire

Ces preuves n'ont pas encore été générées. Elles complètent le dossier mais ne sont pas indispensables :

| Preuve | Comment l'obtenir |
|---|---|
| Journal DHCP (DISCOVER, OFFER, REQUEST, ACK) et résolution DNS locale | `collecte_preuves.sh` sur `rt-ssir` (procédure ci-dessous) |
| Sortie de `test_connexion.sh` | Exécution sur `client-ssir` (procédure ci-dessous) |
| Capture de `voisinage_ip_mac.ps1` retrouvant le routeur par sa MAC | `.\voisinage_ip_mac.ps1 -Interface "Ethernet 2" -Mac 08-00-27-B1-C4-69 -Scan` dans PowerShell, puis capture |

### Procédure de collecte

Depuis WSL, dans le dossier du dépôt :

```bash
# 1. Journaux complets du routeur
scp scripts/collecte_preuves.sh ssir@192.168.1.27:~
ssh -t ssir@192.168.1.27 'bash ~/collecte_preuves.sh'
scp 'ssir@192.168.1.27:~/preuves-rt-ssir-*.tar.gz' preuves/journaux/
tar xzf preuves/journaux/preuves-rt-ssir-*.tar.gz -C preuves/journaux/

# 2. Test de connexion du client (en passant par le routeur avec -J)
scp -J ssir@192.168.1.27 scripts/test_connexion.sh ssir@192.168.51.50:~
ssh -J ssir@192.168.1.27 ssir@192.168.51.50 'bash ~/test_connexion.sh -o ~/test_connexion_client.txt'
scp -J ssir@192.168.1.27 ssir@192.168.51.50:~/test_connexion_client.txt preuves/journaux/
```

Aucune clé privée, aucun mot de passe ni aucune phrase secrète ne figure dans les preuves.
