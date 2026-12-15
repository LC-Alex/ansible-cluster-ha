# Un site web qui survit à la panne d'un serveur

[![CI Ansible](https://github.com/LC-Alex/ansible-cluster-ha/actions/workflows/ci.yml/badge.svg)](https://github.com/LC-Alex/ansible-cluster-ha/actions/workflows/ci.yml)

Huit machines virtuelles Ubuntu, configurées avec Ansible. Si le load balancer actif tombe, un autre reprend son adresse IP et le site continue de répondre.

![lb-1 est hors service : lb-2 reprend l'adresse virtuelle et répartit le trafic entre les trois serveurs web](docs/bascule.svg)

Projet de groupe du Bachelor cybersécurité et IA de l'IPSSI Nice, par [Alex](https://github.com/LC-Alex), [Luca](https://github.com/Lululustucru) et [Duc](https://github.com/letruyenduc).

## Ce qu'on a cassé pour vérifier

| Essai | Résultat |
|---|---|
| Mettre `lb-1` en veille | `lb-2` prend l'adresse virtuelle, le site répond toujours |
| Couper `web-1` | Alerte Discord à la panne, puis au rétablissement |
| Attaquer `web-3` en SSH depuis une autre VM | IP bannie, alerte Discord |
| Joindre un serveur web sans passer par les load balancers | Bloqué par le pare-feu |
| Restaurer les sauvegardes | Réussi sur les quatre machines sauvegardées |

Essais du 15 décembre 2026. L'audit Lynis donne entre 60 et 62 sur 100 selon la machine.

## Comment ça marche

| Rôle | Outils | En pratique |
|---|---|---|
| Rester en ligne | Pacemaker, Corosync, Nginx | L'adresse virtuelle et Nginx basculent ensemble |
| Voir les problèmes | Zabbix, Grafana, Loki | Dix alertes Discord sur les métriques et les logs |
| Bloquer les attaques | UFW, fail2ban, CrowdSec | Une IP bannie par CrowdSec l'est sur sept machines |
| Récupérer les données | Restic | Copie chiffrée chaque jour, restauration testée au déploiement |
| Travailler à trois | GitHub Actions, Semaphore, Authentik | Pull Request et CI obligatoires, playbooks lancés depuis le web |

Deux choix à connaître :

- `deploy-nginx.yml` modifie un load balancer à la fois. Si `nginx -t` refuse la configuration, il remet l'ancienne et s'arrête.
- Aucun secret n'est dans le dépôt. Les playbooks les lisent sur le poste d'administration, et Grafana n'a qu'un accès en lecture à Zabbix.

## Le lancer

Le [guide d'installation](docs/installation.md) donne les prérequis, les commandes dans l'ordre et les adresses des interfaces.

## Ce qui manque pour la production

- Tout tourne sur un seul PC : s'il tombe, tout tombe.
- STONITH est désactivé, donc un nœud défaillant ne peut pas être isolé de force.
- Le cluster Pacemaker a été créé à la main avec `pcs`, pas avec Ansible.
- Les certificats sont autosignés et Zabbix est en HTTP.
- `outils-1` n'est pas encore surveillée ni sauvegardée.
