# Minimal Aira edge image — bakes this repo's nginx/ templates into the
# official nginx image. TLS certificates are MOUNTED at runtime
# (./nginx/ssl -> /etc/nginx/ssl, see docs/tls.md), never baked into the image.
#
# Built from the repo root: `docker build -f nginx/Dockerfile .`
# (compose sets context: . and dockerfile: nginx/Dockerfile).
FROM nginx:1.27-alpine

# Drop the stock default site, then copy our edge config in.
RUN rm -f /etc/nginx/conf.d/default.conf
COPY nginx/nginx.conf      /etc/nginx/nginx.conf
COPY nginx/conf.d/         /etc/nginx/conf.d/
COPY nginx/snippets/       /etc/nginx/snippets/

EXPOSE 80 443
STOPSIGNAL SIGQUIT
CMD ["nginx", "-g", "daemon off;"]
