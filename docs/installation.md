# Installation et utilisation

[Retour au README](../README.md)

## Machines

| Machine | Adresse | Rôle |
|---|---|---|
| `lb-1`, `lb-2`, `lb-3` | 192.168.56.202, .203, .206 | Répartition de charge et terminaison HTTPS |
| `web-1`, `web-2`, `web-3` | 192.168.56.200, .201, .205 | Serveurs web ; `web-3` stocke aussi les sauvegardes |
| `monitoring-1` | 192.168.56.204 | Métriques, logs, tableaux de bord et alertes |
| `outils-1` | 192.168.56.207 | Lancement des playbooks et authentification unique |

## Prérequis

- Des machines Ubuntu Server 24.04 sur le réseau 192.168.56.0/24, avec un utilisateur `alex` membre de `sudo`
- Une clé SSH `~/.ssh/id_ed25519` copiée sur chaque machine
- Ansible sur le poste d'administration (Linux ou WSL)
- Nginx installé sur les load balancers, et le cluster Pacemaker/Corosync avec son adresse virtuelle

Le cluster Pacemaker a été créé à la main avec `pcs` : ce dépôt ne l'automatise pas.

## 1. Récupérer le projet

```bash
git clone https://github.com/LC-Alex/ansible-cluster-ha.git
cd ansible-cluster-ha
ansible-galaxy collection install -r requirements.yml
ansible all -m ping
```

Adaptez `inventory.ini` à vos adresses. Certaines sont aussi écrites dans les playbooks : `grep -rn "192.168.56" .` les liste.

## 2. Serveurs web, sécurité et HTTPS

```bash
ansible-playbook web.yml -K
ansible-playbook security.yml -K
ansible-playbook deploy-nginx.yml -K
```

`security.yml` passe avant `deploy-nginx.yml`, car il crée le certificat TLS dont Nginx a besoin. Il désactive aussi la connexion SSH par mot de passe : vérifiez d'abord que votre clé fonctionne.

```bash
curl -kI https://192.168.56.210    # réponse attendue : 200
```

## 3. Supervision et logs

```bash
ansible-playbook zabbix-server.yml -K
```

Terminez l'assistant web sur `http://192.168.56.204/zabbix`, puis créez un jeton API. Enregistrez-le dans `~/.zbx_token`, et l'URL d'un webhook Discord dans `~/.discord_webhook`.

```bash
chmod 600 ~/.zbx_token ~/.discord_webhook
ansible-playbook zabbix-agents.yml -K
ansible-playbook zabbix-hosts.yml
ansible-playbook grafana.yml -K
ansible-playbook logs.yml -K
```

La surveillance de l'adresse virtuelle (hôte `cluster-web` et scénario « Surveillance VIP ») se crée dans l'interface de Zabbix. L'alerte « Site indisponible » en dépend.

## 4. CrowdSec, sauvegardes et audit

```bash
ansible-playbook bonus.yml -K
```

## 5. Semaphore et Authentik

```bash
bash scripts/creer-outils.sh       # crée la VM dans VMware, depuis WSL
ansible-playbook outils-base.yml -K
ansible-playbook outils.yml -K
```

Le script utilise l'image cloud officielle d'Ubuntu, dont il vérifie l'empreinte. Ses chemins (`F:\VMs\IPSSI`) sont à adapter.

## Utilisation

| Service | Adresse |
|---|---|
| Site web | `https://192.168.56.210` |
| Grafana | `https://192.168.56.204:3000` |
| Zabbix | `http://192.168.56.204/zabbix` |
| Authentik | `https://192.168.56.207` |
| Semaphore | `https://192.168.56.207:8443` |

| Besoin | Commande |
|---|---|
| Mettre à jour les serveurs web, un par un | `ansible-playbook update.yml -K` |
| Relancer l'audit de sécurité | `ansible-playbook lynis.yml -K` |
| Voir l'état du cluster (sur un load balancer) | `sudo pcs status` |
| Voir les IP bannies (sur `monitoring-1`) | `sudo cscli decisions list` |

### Ajouter un serveur web

1. Ajoutez sa ligne dans `[webservers]` de `inventory.ini`.
2. Copiez la clé : `ssh-copy-id -i ~/.ssh/id_ed25519.pub alex@<adresse>`.
3. Lancez `ansible-playbook add-server.yml -K`, puis `logs.yml` et `crowdsec.yml`.

## Secrets

Aucun secret n'est stocké dans le dépôt. Les playbooks les lisent sur le poste d'administration.

| Emplacement | Contenu | Origine |
|---|---|---|
| `~/.zbx_token` | Jeton API Zabbix | À créer |
| `~/.discord_webhook` | Webhook Discord | À créer |
| `~/.grafana_zbx_token`, `~/.grafana_admin` | Accès de Grafana | Générés |
| `~/.crowdsec/`, `~/.outils/` | Accès de CrowdSec, Semaphore et Authentik | Générés |
| `~/.restic_password` | Clé des sauvegardes | Généré |

> [!WARNING]
> Gardez une copie de `~/.restic_password` ailleurs : sans lui, les sauvegardes sont illisibles.
