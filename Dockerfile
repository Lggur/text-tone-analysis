FROM scratch
COPY target/rootfs/ /
USER 10001:10001
EXPOSE 8080
ENTRYPOINT ["/java/bin/java", "-XX:MaxRAMPercentage=60", "-jar", "/app.jar"]
