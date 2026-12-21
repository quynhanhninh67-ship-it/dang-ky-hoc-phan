FROM maven:3.9.9-eclipse-temurin-21 AS build
WORKDIR /build
COPY pom.xml .
COPY src/main ./src/main
RUN mvn -B -Dmaven.test.skip=true package dependency:copy-dependencies

FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /build/target/classes ./classes
COPY --from=build /build/target/dependency ./lib
USER 10001:10001
EXPOSE 8080
ENTRYPOINT ["java", "-cp", "classes:lib/*", "vn.utt.dkhp.api.ApiServer"]
