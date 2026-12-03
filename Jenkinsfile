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

        stage('Build & Test Maven') {
            steps {
                // Maven via Docker (no mvn installed on the agent) + MySQL reachable on devops-net for @SpringBootTest
                sh """
                    docker run --rm \
                        --network ${NETWORK_NAME} \
                        -u \$(id -u):\$(id -g) \
                        -e HOME=/tmp \
                        -e SPRING_DATASOURCE_URL='jdbc:mysql://mysql:3306/test_db?createDatabaseIfNotExist=true&allowPublicKeyRetrieval=true&useSSL=false' \
                        -e SPRING_DATASOURCE_USERNAME=root \
                        -e SPRING_DATASOURCE_PASSWORD=root \
                        -v "\$PWD":/app \
                        -v /var/lib/jenkins/.m2:/tmp/.m2 \
                        -w /app \
                        maven:3.9-eclipse-temurin-17 \
                        mvn clean test package
                """
            }
        }

        stage('Docker Build') {
            steps {
                // Builds backend-app:latest and tags it for the private registry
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

        stage('Vérification avec logs') {
            steps {
                sh 'sleep 10'
                sh 'docker ps'
                sh 'docker logs backend-app'
            }
        }
    }
}
