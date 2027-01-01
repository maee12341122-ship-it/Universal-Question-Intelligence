FROM node:22-alpine
ENV NODE_ENV=production
ENV HOST=0.0.0.0
ENV PORT=8080
WORKDIR /app
COPY package.json ./package.json
COPY packages ./packages
COPY apps ./apps
EXPOSE 8080
CMD ["npm","run","start:api"]
