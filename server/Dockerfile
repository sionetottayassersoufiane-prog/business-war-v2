FROM node:24-bookworm-slim

ENV NODE_ENV=production DATA_DIR=/data PORT=3000 BUSINESS_WAR_HOSTED=1
WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends gosu && rm -rf /var/lib/apt/lists/*
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund
COPY src ./src
COPY public ./public
COPY start.sh /usr/local/bin/business-war-start

ENTRYPOINT ["sh", "/usr/local/bin/business-war-start"]
EXPOSE 3000
CMD ["node", "src/index.js"]
