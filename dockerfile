FROM node:lts-slim

WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci

COPY collections ./collections
COPY environments ./environments

CMD ["npm", "run", "test:report"]