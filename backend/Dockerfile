# Build context is the repo root (docker-compose sets it) so the shared db/migrations can be packaged.
FROM maven:3.9-eclipse-temurin-21-alpine AS build
WORKDIR /workspace
COPY db/migrations ./db/migrations
COPY backend/pom.xml ./backend/pom.xml
WORKDIR /workspace/backend
RUN mvn -q dependency:go-offline
COPY backend/src ./src
RUN mvn -q clean package -DskipTests

FROM eclipse-temurin:21-jre-alpine
WORKDIR /app
COPY --from=build /workspace/backend/target/*.jar app.jar
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]
