FROM python:3.12-slim-bookworm AS models
WORKDIR /src
COPY benchmarks/portable /src
RUN python kogito/export_models.py /src /models

FROM maven:3.9.11-eclipse-temurin-21 AS build
WORKDIR /src
ENV MAVEN_OPTS="-Xmx1300m -XX:ActiveProcessorCount=2"
COPY benchmarks/portable/kogito/pom.xml .
COPY benchmarks/portable/kogito/src ./src
COPY --from=models /models ./src/main/resources
RUN --mount=type=cache,target=/root/.m2,sharing=locked mvn -B -q package -DskipTests

FROM eclipse-temurin:21.0.9_10-jre
WORKDIR /app
COPY --from=build /src/target/quarkus-app .
ENTRYPOINT ["java", "-jar", "quarkus-run.jar"]
