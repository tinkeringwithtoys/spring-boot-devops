# Ateliers 3 → 5 — Pipeline CI/CD Jenkins (Docker, Registry privé, SonarQube, Docker Compose)

Projet **Spring Boot** déployé en **Continuous Delivery** via un pipeline **Jenkins (Jenkinsfile)** :
build Maven → build Docker → push vers un **registry privé** → déploiement **MySQL + backend-app** en containers Docker,
puis (Atelier 5) déploiement de la stack complète via **Docker Compose**.

## Structure du projet

```text
spring-boot-devops/
├── src/                 # Code source Spring Boot (tn.esprit.backend)
├── pom.xml              # Build Maven (Spring Boot 3, Java 17)
├── Dockerfile           # Image runtime : eclipse-temurin:17-jre-alpine + copie du JAR produit par Maven
├── .dockerignore        # Contexte de build allégé
├── docker-compose.yml   # (Atelier 5) Stack MySQL + Spring Boot, volume persistant, réseau devops-net
├── Jenkinsfile          # Pipeline CD complet (8 stages)
└── README.md            # Ce fichier
```

## Pipeline CD (Jenkinsfile) — 8 stages

| # | Stage | Description / Commandes |
|---|-------|--------------------------|
| 1 | **Checkout** | `checkout scm` — récupère le code depuis GitHub (`*/main`) |
| 2 | **Déploiement MySQL** | `docker network create devops-net` puis `docker run -d --name mysql --network devops-net -e MYSQL_ROOT_PASSWORD=root -e MYSQL_DATABASE=test_db -p 3307:3306 mysql:8.0` (+ 15 s d'attente d'initialisation) |
| 3 | **Build & Test Maven** | `docker run --rm maven:3.9-eclipse-temurin-17 mvn clean test package` — exécute les tests unitaires (`@SpringBootTest`) avec MySQL accessible sur `devops-net`, puis produit le JAR |
| 4 | **Docker Build** | `docker build -t backend-app:latest -t localhost:5000/backend-app:latest .` — image multi-stage |
| 5 | **Docker Push** | Login via **Jenkins Credentials** (`registry-creds`) : `echo "$REGISTRY_PASS" \| docker login localhost:5000 -u "$REGISTRY_USER" --password-stdin` puis `docker push localhost:5000/backend-app:latest` et `docker logout` |
| 6 | **Déploiement backend-app** | `docker pull localhost:5000/backend-app:latest` puis `docker run -d --name backend-app --network devops-net -p 8085:8080 -e SPRING_DATASOURCE_URL=... backend-app:latest` (remplace l'ancien conteneur) |
| 7 | **Vérification avec logs** | `sleep 15`, `docker ps`, `docker compose ps`, `docker logs mysqldb --tail 20`, `docker logs springapp --tail 40` |
| 8 | **Deploy with Docker Compose** | `docker compose up -d` — déploie la stack `docker-compose.yml` (MySQL + Spring Boot, volume `mysql-data`, réseau `devops-net`, attente du healthcheck MySQL) puis `docker compose ps` |

## Registry privé

Registry Docker **privé local** tourne sur le port **5000** :

```bash
docker run -d -p 5000:5000 --restart=always --name registry registry:2
```

L'image est poussée sous `localhost:5000/backend-app:latest`. L'authentification passe par
les **Credentials Jenkins** (ID `registry-creds`, type *Username with password*), consommés
dans le stage *Docker Push* avec `withCredentials([...])`.

## Atelier 5 — Déploiement avec Docker Compose

`docker-compose.yml` décrit la stack complète :

| Service | Image | Port(s) hôte | Rôle |
|---------|-------|--------------|------|
| `mysqldb` | `mysql:8.0` | `3306` | Base `devops_db`, volume nommé `mysql-data` (persistance), healthcheck `mysqladmin ping` |
| `springapp` | `localhost:5000/backend-app:latest` | `8080` + `8090` | Backend Spring Boot, démarré **après** MySQL (`depends_on: condition: service_healthy`) |

- **Communication inter-services** : réseau commun `devops-net`, le backend joint MySQL via le DNS interne
  `jdbc:mysql://mysqldb:3306/devops_db?createDatabaseIfNotExist=true...`
- **Persistance** : volume nommé `mysql-data` monté sur `/var/lib/mysql` → les données survivent à `docker compose down`
  (seul `down -v` les supprime).
- **Redémarrage** : `restart: always` sur les deux services.
- **Accès** : le port `8090` est ajouté en plus de `8080` car le port `8080` de Windows est déjà occupé
  par un service Oracle sur ce poste (Swagger : http://localhost:8090/swagger-ui/index.html).

```bash
docker compose up -d            # déploiement de la stack
docker compose ps               # état des services
docker compose logs -f springapp
docker compose down             # arrêt (les données MySQL sont conservées)
docker compose down -v          # arrêt + suppression du volume
```

## Commandes Docker clés

```bash
# Build de l'image (étapes 4)
docker build -t backend-app:latest -t localhost:5000/backend-app:latest .

# Login + push registry privé (étape 5)
echo "$REGISTRY_PASS" | docker login localhost:5000 -u "$REGISTRY_USER" --password-stdin
docker push localhost:5000/backend-app:latest
docker logout localhost:5000

# Déploiement (étapes 2 et 6)
docker network create devops-net
docker run -d --name mysql --network devops-net -e MYSQL_ROOT_PASSWORD=root -e MYSQL_DATABASE=test_db -p 3307:3306 mysql:8.0
docker run -d --name backend-app --network devops-net -p 8085:8080 \
  -e SPRING_DATASOURCE_URL="jdbc:mysql://mysql:3306/test_db?createDatabaseIfNotExist=true&allowPublicKeyRetrieval=true&useSSL=false" \
  -e SPRING_DATASOURCE_USERNAME=root -e SPRING_DATASOURCE_PASSWORD=root \
  localhost:5000/backend-app:latest

# Vérification (étape 7)
docker ps
docker logs backend-app
```

## Accès

| Service | URL |
|---------|-----|
| Jenkins | http://localhost:9090 |
| Registry privé | http://localhost:5000/v2/ |
| Backend (deploy) | http://localhost:8085 |
| Backend (Docker Compose) | http://localhost:8090 |
| Swagger UI | http://localhost:8090/swagger-ui/index.html |
| MySQL (host) | localhost:3307 |
| SonarQube (Atelier 4) | http://localhost:9000 |
