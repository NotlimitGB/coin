FROM node:24-alpine AS frontend
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY index.html vite.config.js ./
COPY public ./public
COPY src ./src
COPY backend/server.js ./backend/server.js
COPY eslint.config.js ./eslint.config.js
RUN npm run lint && node --check backend/server.js
RUN VITE_BASE=/ npm run build

FROM node:24-alpine AS backend-deps
WORKDIR /app/backend
COPY backend/package*.json ./
RUN npm ci --omit=dev --no-audit --no-fund

FROM node:24-alpine
ENV NODE_ENV=production PORT=3000
WORKDIR /app
COPY --from=backend-deps /app/backend/node_modules ./backend/node_modules
COPY backend/package.json backend/server.js ./backend/
COPY --from=frontend /app/dist ./dist
USER node
EXPOSE 3000
CMD ["node", "backend/server.js"]
