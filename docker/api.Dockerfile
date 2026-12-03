FROM debian:bookworm-slim@sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e
COPY .rapidoris/api/rapidoris /usr/local/bin/rapidoris
ENV RAPIDORIS_BIND=0.0.0.0:8080
EXPOSE 8080
USER 10001:10001
ENTRYPOINT ["/usr/local/bin/rapidoris"]
