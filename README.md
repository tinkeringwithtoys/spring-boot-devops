# Atelier 3 — Automatisation du processus CD avec Jenkinsfile

Projet **Spring Boot** déployé en **Continuous Delivery** via un pipeline **Jenkins (Jenkinsfile)** :
build Maven → build Docker → push vers un **registry privé** → déploiement **MySQL + backend-app** en containers Docker.

## Structure du projet

```text
spring-boot-devops/
├── src/                 # Code source Spring Boot (tn.esprit.backend)
├── pom.xml              # Build Maven (Spring Boot 3, Java 17)
├── Dockerfile           # Build multi-stage : maven:3.9-eclipse-temurin-17 → eclipse-temurin:17-jre-alpine
├── Jenkinsfile          # Pipeline CD complet (7 stages)
└── README.md            # Ce fichier
```

## Pipeline CD (Jenkinsfile) — 7 stages

| # | Stage | Description / Commandes |
|---|-------|--------------------------|
| 1 | **Checkout** | `checkout scm` — récupère le code depuis GitHub (`*/main`) |
| 2 | **Déploiement MySQL** | `docker network create devops-net` puis `docker run -d --name mysql --network devops-net -e MYSQL_ROOT_PASSWORD=root -e MYSQL_DATABASE=test_db -p 3307:3306 mysql:8.0` (+ 15 s d'attente d'initialisation) |
| 3 | **Build & Test Maven** | `docker run --rm maven:3.9-eclipse-temurin-17 mvn clean test package` — exécute les tests unitaires (`@SpringBootTest`) avec MySQL accessible sur `devops-net`, puis produit le JAR |
| 4 | **Docker Build** | `docker build -t backend-app:latest -t localhost:5000/backend-app:latest .` — image multi-stage |
| 5 | **Docker Push** | Login via **Jenkins Credentials** (`registry-creds`) : `echo "$REGISTRY_PASS" \| docker login localhost:5000 -u "$REGISTRY_USER" --password-stdin` puis `docker push localhost:5000/backend-app:latest` et `docker logout` |
| 6 | **Déploiement backend-app** | `docker pull localhost:5000/backend-app:latest` puis `docker run -d --name backend-app --network devops-net -p 8085:8080 -e SPRING_DATASOURCE_URL=... backend-app:latest` (remplace l'ancien conteneur) |
| 7 | **Vérification avec logs** | `sleep 10`, `docker ps` (conteneurs Up), `docker logs backend-app` (banner Spring Boot démarré) |

## Registry privé

Registry Docker **privé local** tourne sur le port **5000** :

```bash
docker run -d -p 5000:5000 --restart=always --name registry registry:2
```

L'image est poussée sous `localhost:5000/backend-app:latest`. L'authentification passe par
les **Credentials Jenkins** (ID `registry-creds`, type *Username with password*), consommés
dans le stage *Docker Push* avec `withCredentials([...])`.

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
| MySQL (host) | localhost:3307 |
| SonarQube (Atelier 4) | http://localhost:9000 |
