<#
voisinage_ip_mac.ps1 - Liste les voisins reseau (table ARP / NDP) : adresse IP <-> adresse MAC
Sert a retrouver l'adresse IP d'une machine (ex. le routeur) a partir de son adresse MAC.

Utilisation :
  Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
  .\voisinage_ip_mac.ps1                                        # mode interactif, IPv4, tri par IP
  .\voisinage_ip_mac.ps1 -Interface "Ethernet 2"                # interface precise, tri par IP
  .\voisinage_ip_mac.ps1 -Interface "Ethernet 2" -Sort mac      # tri par MAC
  .\voisinage_ip_mac.ps1 -Interface "Ethernet 2" -Family ipv6 -Sort mac
  .\voisinage_ip_mac.ps1 -Interface "Ethernet 2" -Mac 08-00-27-B1-C4-69 -Scan
#>
[CmdletBinding()]
param(
    [string]$Interface,
    [ValidateSet('ipv4', 'ipv6')][string]$Family = 'ipv4',
    [ValidateSet('ip', 'mac')][string]$Sort = 'ip',
    [string]$Mac,
    [switch]$Scan
)

# Mode interactif : choix de l'interface
if (-not $Interface) {
    $adapters = @(Get-NetAdapter | Where-Object { $_.Status -eq 'Up' } | Sort-Object Name)
    Write-Host "Interfaces actives :"
    for ($i = 0; $i -lt $adapters.Count; $i++) {
        Write-Host ("  [{0}] {1,-30} {2,-40} {3}" -f $i, $adapters[$i].Name, $adapters[$i].InterfaceDescription, $adapters[$i].MacAddress)
    }
    $choix = Read-Host "Numero de l'interface (Entree = toutes)"
    if ($choix -ne '') { $Interface = $adapters[[int]$choix].Name }
}

$af = if ($Family -eq 'ipv6') { 'IPv6' } else { 'IPv4' }

# Balayage optionnel du /24 pour remplir la table ARP
if ($Scan) {
    if ($Interface -and $af -eq 'IPv4') {
        $ipInfo = Get-NetIPAddress -InterfaceAlias $Interface -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($ipInfo) {
            $base = ($ipInfo.IPAddress -split '\.')[0..2] -join '.'
            Write-Host "Balayage de $base.1-254 sur $Interface ..."
            $taches = 1..254 | ForEach-Object { (New-Object System.Net.NetworkInformation.Ping).SendPingAsync("$base.$_", 500) }
            try { [System.Threading.Tasks.Task]::WaitAll($taches) } catch { }
        }
        else { Write-Warning "Pas d'adresse IPv4 sur $Interface : balayage ignore." }
    }
    else { Write-Warning "Balayage possible uniquement en IPv4 avec une interface precise : ignore." }
}

# Lecture de la table des voisins
$params = @{ AddressFamily = $af }
if ($Interface) { $params.InterfaceAlias = $Interface }

$voisins = Get-NetNeighbor @params -ErrorAction SilentlyContinue | Where-Object {
    $_.LinkLayerAddress -and
    $_.LinkLayerAddress -ne '00-00-00-00-00-00' -and
    $_.LinkLayerAddress -ne 'FF-FF-FF-FF-FF-FF' -and
    $_.State -notin @('Unreachable', 'Permanent')
}

if ($Mac) {
    $macNorm = ($Mac -replace '[:\.]', '-').ToUpper()
    $voisins = $voisins | Where-Object { $_.LinkLayerAddress -eq $macNorm }
}

$resultats = $voisins | Select-Object @{n = 'AdresseIP'; e = { $_.IPAddress } },
                                      @{n = 'AdresseMAC'; e = { $_.LinkLayerAddress } },
                                      @{n = 'Etat'; e = { $_.State } },
                                      @{n = 'Interface'; e = { $_.InterfaceAlias } }

if ($Sort -eq 'mac') {
    $resultats = $resultats | Sort-Object AdresseMAC
}
elseif ($af -eq 'IPv4') {
    $resultats = $resultats | Sort-Object { [version]$_.AdresseIP }
}
else {
    $resultats = $resultats | Sort-Object AdresseIP
}

Write-Host ""
Write-Host "Voisins $Family (tri par $Sort)"
if ($resultats) {
    $resultats | Format-Table -AutoSize
    Write-Host ("{0} voisin(s) trouve(s)." -f @($resultats).Count)
}
else {
    Write-Host "(aucun voisin trouve - essayez l'option -Scan)"
}
