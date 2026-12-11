pipeline {
    agent any

    environment {
        REGISTRY     = 'localhost:5000'
        IMAGE_NAME   = 'backend-app'
        IMAGE_TAG    = 'latest'
        FULL_IMAGE   = "${REGISTRY}/${IMAGE_NAME}:${IMAGE_TAG}"
        NETWORK_NAME = 'devops-net'
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Build & Test Maven') {
            steps {
                // Maven via Docker (pas de mvn installé sur l'agent) — tests H2 en mémoire, aucune DB externe requise
                sh """
                    docker run --rm \
                        -u \$(id -u):\$(id -g) \
                        -e HOME=/tmp \
                        -v "\$PWD":/app \
                        -v /home/sliti/m2repo:/tmp/.m2/repository \
                        -w /app \
                        maven:3.9-eclipse-temurin-17 \
                        mvn clean test package
                """
            }
        }

        stage('Docker Build') {
            steps {
                // Construit backend-app:latest et le tagge pour le registre privé
                sh "docker build -t ${IMAGE_NAME}:${IMAGE_TAG} -t ${FULL_IMAGE} ."
            }
        }

        stage('Docker Push') {
            steps {
                withCredentials([usernamePassword(
                    credentialsId: 'registry-creds',
                    usernameVariable: 'REGISTRY_USER',
                    passwordVariable: 'REGISTRY_PASS'
                )]) {
                    sh 'echo "$REGISTRY_PASS" | docker login localhost:5000 -u "$REGISTRY_USER" --password-stdin'
                    sh "docker push ${FULL_IMAGE}"
                    sh 'docker logout localhost:5000'
                }
            }
        }

        stage('Déploiement MySQL') {
            steps {
                sh """
                    docker network inspect ${NETWORK_NAME} >/dev/null 2>&1 || docker network create ${NETWORK_NAME}
                    if [ ! "\$(docker ps -q -f name=^/mysql\$)" ]; then
                        if [ "\$(docker ps -aq -f status=exited -f name=^/mysql\$)" ]; then
                            docker rm mysql
                        fi
                        docker run -d \
                            --restart=always \
                            --name mysql \
                            --network ${NETWORK_NAME} \
                            -e MYSQL_ROOT_PASSWORD=root \
                            -e MYSQL_DATABASE=test_db \
                            -p 3307:3306 \
                            mysql:8.0
                        echo "Waiting 15s for MySQL to initialize..."
                        sleep 15
                    fi
                """
            }
        }

        stage('Déploiement backend-app') {
            steps {
                sh """
                    docker stop backend-app || true
                    docker rm backend-app || true
                    docker pull ${FULL_IMAGE}
                    docker run -d \
                        --restart=always \
                        --name backend-app \
                        --network ${NETWORK_NAME} \
                        -p 8085:8080 \
                        -e SPRING_DATASOURCE_URL="jdbc:mysql://mysql:3306/test_db?createDatabaseIfNotExist=true&allowPublicKeyRetrieval=true&useSSL=false" \
                        -e SPRING_DATASOURCE_USERNAME=root \
                        -e SPRING_DATASOURCE_PASSWORD=root \
                        ${FULL_IMAGE}
                """
            }
        }

        stage('Deploy with Docker Compose') {
            steps {
                // Déploiement complet (MySQL + Spring Boot) décrit dans docker-compose.yml
                sh 'docker compose up -d'
                sh 'docker compose ps'
            }
        }

        stage('Vérification avec logs') {
            steps {
                sh 'sleep 15'
                sh 'docker ps'
                sh 'docker compose ps'
                sh 'docker logs mysqldb --tail 20'
                sh 'docker logs springapp --tail 40'
            }
        }
    }
}
