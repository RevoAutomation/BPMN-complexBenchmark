FROM maven:3.9.11-eclipse-temurin-21 AS build
WORKDIR /src
ENV MAVEN_OPTS="-Xmx1300m -XX:ActiveProcessorCount=2"
COPY pom.xml .
COPY src ./src
RUN --mount=type=cache,target=/root/.m2,sharing=locked mvn -B -q package -DskipTests

FROM eclipse-temurin:21.0.9_10-jre
WORKDIR /app
COPY --from=build /src/target/quarkus-app .
ENTRYPOINT ["java", "-jar", "quarkus-run.jar"]
