# Infrastructure web répartie — Ansible + Pacemaker + Zabbix

Projet de groupe IPSSI (Alex, Duc, Luca) : 3 serveurs web Nginx derrière 3 load balancers en cluster
Pacemaker/Corosync (VIP 192.168.56.210), supervisés par Zabbix 7.0.

```
            clients ──HTTPS──> VIP .210 (Pacemaker)
                                │
          ┌─────────────┬───────┴─────┬─────────────┐
        lb-1 .202     lb-2 .203     lb-3 .206   (actif/passif)
          └───── upstream round-robin ──────┘
        web-1 .200    web-2 .201    web-3 .205
                 monitoring-1 .204 (Zabbix)
```

## Playbooks
| Fichier | Rôle |
|---|---|
| `web.yml` | Nginx + page d'identification sur les serveurs web |
| `deploy-nginx.yml` | Config des LB générée depuis l'inventaire (upstream, HTTPS) |
| `security.yml` | UFW, fail2ban, SSH par clé uniquement, certificat TLS de la VIP |
| `zabbix-server.yml` / `zabbix-agents.yml` | Serveur et agents Zabbix |
| `zabbix-hosts.yml` | Hôtes, scénarios web et triggers via l'API Zabbix (idempotent) |
| `grafana.yml` | Grafana en HTTPS, tableau de bord et alertes Discord sur les données Zabbix |
| `logs.yml` | Logs centralisés : Loki sur monitoring-1, agent Alloy sur les 7 machines |
| `bonus.yml` | Lance d'un coup CrowdSec, les sauvegardes, les logs et l'audit Lynis |
| `crowdsec.yml` | Une IP qui attaque une machine est bannie sur toutes |
| `backup.yml` | Sauvegardes Restic chiffrées et quotidiennes, avec test de restauration |
| `lynis.yml` | Audit de sécurité avec score sur 100 |
| `outils.yml` | Authentik (compte unique, branché sur Grafana) et Semaphore (playbooks depuis une page web) |
| `scripts/creer-outils.sh` | Crée la VM `outils-1` dans VMware sans installateur |
| `add-server.yml` | Intégration complète d'un nouveau serveur |
| `update.yml` | Mises à jour une machine à la fois |

## Déploiement
```bash
ansible-galaxy collection install -r requirements.yml
ansible-playbook security.yml -K        # 1. pare-feu, SSH, certificat TLS
ansible-playbook deploy-nginx.yml -K    # 2. config HTTPS (a besoin du certificat)
```

## Travailler à plusieurs
Une branche par modification, une Pull Request, et la CI doit être verte avant de fusionner.

## Limites connues (lab)
- STONITH désactivé : en production, le fencing est obligatoire contre le split-brain.
- Certificat autosigné : le navigateur affiche un avertissement.
- L'interface Zabbix est encore en HTTP (réseau host-only).

## Ajouter un serveur
1. Ajouter la ligne dans `inventory.ini`
2. `ssh-copy-id -i ~/.ssh/id_ed25519.pub alex@<ip>`
3. `ansible-playbook add-server.yml -K`

## Secrets
Aucun secret dans le dépôt. Ils sont lus sur le poste d'administration (`chmod 600`) :
`~/.zbx_token`, `~/.discord_webhook`, `~/.grafana_zbx_token`, `~/.grafana_admin`, `~/.crowdsec/` et `~/.restic_password` (les quatre derniers sont générés).
Grafana lit Zabbix avec un compte dédié en **lecture seule**.
