# One container: builds the Flutter web app, then runs the Node backend that serves it and the API.
#   docker build -t fixit-connect . && docker run -p 3000:3000 fixit-connect
FROM ghcr.io/cirruslabs/flutter:stable AS web
WORKDIR /src/app
COPY app/ ./
RUN flutter config --enable-web && flutter create --org bw.fixit --project-name fixit_connect --platforms web . \
 && flutter pub get && bash tool/icons.sh && flutter build web --release --no-web-resources-cdn

# Official Node image through AWS's mirror of Docker Hub, which avoids Docker Hub's anonymous pull limits.
FROM public.ecr.aws/docker/library/node:22-alpine
ENV NODE_ENV=production PORT=3000 WEB_DIR=../app/build/web DATA_FILE=/data/data.json
WORKDIR /srv/backend
COPY backend/ ./
COPY --from=web /src/app/build/web /srv/app/build/web
RUN mkdir -p /data && chown node:node /data
USER node
EXPOSE 3000
CMD ["node", "server.js"]
