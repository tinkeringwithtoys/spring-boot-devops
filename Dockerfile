# Image d'exécution : le JAR est produit par le pipeline Maven
# (stage "Build & Test Maven" du Jenkinsfile), puis copié ici.
#
# Pourquoi pas un build multi-stage ? Le réseau du lab est très lent :
# re-télécharger toutes les dépendances Maven à chaque `docker build`
# rendrait le pipeline inexploitable. On construit donc le JAR une
# seule fois (avec le cache ~/.m2 partagé) et l'image ne fait que le copier.
#
# Build manuel :
#   mvn clean package -DskipTests && docker build -t backend-app:latest .
FROM eclipse-temurin:17-jre-alpine

WORKDIR /app
COPY target/*.jar app.jar

EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]
