FROM dart:stable AS build
WORKDIR /app
COPY pubspec.* ./
RUN dart pub get
COPY . .
RUN dart compile exe bin/server.dart -o /app/server

FROM debian:bookworm-slim
RUN useradd --system --uid 10001 sipbumil && mkdir -p /data && chown sipbumil /data
COPY --from=build /app/server /usr/local/bin/sip-bumil-server
USER sipbumil
ENV SIP_BACKEND_HOST=0.0.0.0 SIP_BACKEND_PORT=8088 SIP_BACKEND_DB=/data/sip_bumil_server.sqlite
EXPOSE 8088
ENTRYPOINT ["/usr/local/bin/sip-bumil-server"]
