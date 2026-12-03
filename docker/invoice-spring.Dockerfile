FROM maven:3.9.11-eclipse-temurin-21 AS build
ARG ENGINE
WORKDIR /src
ADD https://github.com/Marcin-Pankowski/camunda7-alternatives-benchmark.git#656f8f2524d6abff7459546313198d5385c4a267:apps/${ENGINE} .
RUN --mount=type=cache,target=/root/.m2,sharing=locked mvn -B -q package -DskipTests

FROM eclipse-temurin:21.0.9_10-jre
WORKDIR /app
COPY --from=build /src/target/app.jar .
ENTRYPOINT ["java", "-jar", "app.jar"]
