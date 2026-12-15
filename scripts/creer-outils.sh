#!/bin/bash
# Crée la VM outils-1 dans VMware Workstation, depuis WSL, sans installateur :
# image cloud officielle Ubuntu 24.04 + cloud-init (IP, utilisateur, clé SSH).
# Lancement : bash scripts/creer-outils.sh
set -euo pipefail

NOM=outils-1
IP=192.168.56.207
RAM=4096
DISQUE=30GB
DOSSIER=/mnt/f/VMs/IPSSI/$NOM
VMW="/mnt/c/Program Files (x86)/VMware/VMware Workstation"
URL=https://cloud-images.ubuntu.com/noble/current
IMG=noble-server-cloudimg-amd64.vmdk
CACHE=$HOME/.cache/outils-vm
# Plage d'adresses MAC réservée par VMware aux adresses fixes.
MAC1=00:50:56:2a:07:01
MAC2=00:50:56:2a:07:02

stop() { echo "ERREUR : $*" >&2; exit 1; }

echo "1/5 Vérifications"
[ -x "$VMW/vmrun.exe" ] || stop "vmrun.exe introuvable dans $VMW"
[ -x "$VMW/vmware-vdiskmanager.exe" ] || stop "vmware-vdiskmanager.exe introuvable"
[ -d /mnt/f/VMs/IPSSI ] || stop "dossier F:\\VMs\\IPSSI introuvable"
[ ! -e "$DOSSIER" ] || stop "$DOSSIER existe déjà : je n'écrase rien"
! ping -c1 -W1 "$IP" >/dev/null 2>&1 || stop "l'adresse $IP est déjà utilisée"
LIBRE=$(df --output=avail -BG /mnt/f | tail -1 | tr -dc 0-9)
[ "$LIBRE" -ge 40 ] || stop "il faut 40 Go libres sur F: (il en reste $LIBRE)"
CLE=$(ssh-keygen -y -f ~/.ssh/id_ed25519) || stop "clé ~/.ssh/id_ed25519 illisible"

echo "2/5 Image Ubuntu 24.04 officielle (environ 600 Mo)"
mkdir -p "$CACHE"; cd "$CACHE"
curl -fsS -o SHA256SUMS "$URL/SHA256SUMS"
SOMME=$(awk -v f="$IMG" '$2=="*"f || $2==f {print $1}' SHA256SUMS)
[ -n "$SOMME" ] || stop "$IMG absent de la liste officielle"
if ! echo "$SOMME  $IMG" | sha256sum -c --status 2>/dev/null; then
  curl -f --progress-bar -o "$IMG" "$URL/$IMG"
  echo "$SOMME  $IMG" | sha256sum -c --status || stop "image corrompue, relance le script"
fi
echo "    empreinte vérifiée"

echo "3/5 Disque de $DISQUE sur F:"
mkdir "$DOSSIER"
cp "$IMG" "$DOSSIER/source.vmdk"
cd "$DOSSIER"
"$VMW/vmware-vdiskmanager.exe" -r source.vmdk -t 0 "$NOM.vmdk" >/dev/null
"$VMW/vmware-vdiskmanager.exe" -x "$DISQUE" "$NOM.vmdk" >/dev/null
rm -f -- "$DOSSIER/source.vmdk"

echo "4/5 Configuration"
META=$(base64 -w0 <<EOF
instance-id: $NOM-$(date +%s)
local-hostname: $NOM
network:
  version: 2
  ethernets:
    ens33:
      match: {macaddress: "$MAC1"}
      set-name: ens33
      dhcp4: true
    ens34:
      match: {macaddress: "$MAC2"}
      set-name: ens34
      dhcp4: false
      addresses: [$IP/24]
EOF
)
# Aucun mot de passe ici : sudo sans mot de passe est provisoire, le playbook
# outils-base.yml le retire et reprend le mot de passe des autres VM.
UDATA=$(base64 -w0 <<EOF
#cloud-config
timezone: Europe/Paris
ssh_pwauth: false
disable_root: true
users:
  - name: alex
    groups: [sudo, adm]
    shell: /bin/bash
    lock_passwd: true
    sudo: "ALL=(ALL) NOPASSWD:ALL"
    ssh_authorized_keys:
      - $CLE
EOF
)
cat > "$NOM.vmx" <<EOF
.encoding = "UTF-8"
config.version = "8"
virtualHW.version = "21"
displayName = "$NOM"
guestOS = "ubuntu-64"
firmware = "efi"
numvcpus = "2"
memsize = "$RAM"
pciBridge0.present = "TRUE"
pciBridge4.present = "TRUE"
pciBridge4.virtualDev = "pcieRootPort"
pciBridge4.functions = "8"
vmci0.present = "TRUE"
scsi0.present = "TRUE"
scsi0.virtualDev = "pvscsi"
scsi0:0.present = "TRUE"
scsi0:0.fileName = "$NOM.vmdk"
serial0.present = "TRUE"
serial0.fileType = "file"
serial0.fileName = "console.log"
ethernet0.present = "TRUE"
ethernet0.connectionType = "nat"
ethernet0.virtualDev = "vmxnet3"
ethernet0.addressType = "static"
ethernet0.address = "$MAC1"
ethernet1.present = "TRUE"
ethernet1.connectionType = "hostonly"
ethernet1.virtualDev = "vmxnet3"
ethernet1.addressType = "static"
ethernet1.address = "$MAC2"
guestinfo.metadata = "$META"
guestinfo.metadata.encoding = "base64"
guestinfo.userdata = "$UDATA"
guestinfo.userdata.encoding = "base64"
EOF

echo "5/5 Démarrage (1 à 3 minutes)"
"$VMW/vmrun.exe" -T ws start "$(wslpath -w "$DOSSIER/$NOM.vmx")" gui
for _ in $(seq 60); do
  if ssh -o BatchMode=yes -o ConnectTimeout=3 -o StrictHostKeyChecking=accept-new alex@"$IP" true 2>/dev/null; then
    ssh alex@"$IP" 'cloud-init status --wait >/dev/null; echo "OK : $(hostname) $(hostname -I)"; free -h | sed -n 2p; df -h / | tail -1'
    exit 0
  fi
  sleep 5
done
stop "la VM a démarré mais SSH ne répond pas sur $IP. Envoie une capture de sa fenêtre VMware."
