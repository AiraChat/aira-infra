# Aira Infra — convenience targets.
# Copy .env.example to .env first: `cp .env.example .env`
.DEFAULT_GOAL := help

DEV  := docker compose -f docker-compose.example.yml
PROD := docker compose -f docker-compose.prod.example.yml

.PHONY: help up down logs ps prod-up prod-down nginx-test cdn-purge deploy

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'

up: ## Start the dev stack (detached)
	$(DEV) up -d

down: ## Stop the dev stack
	$(DEV) down

logs: ## Tail dev stack logs
	$(DEV) logs -f --tail=100

ps: ## Show dev stack status
	$(DEV) ps

prod-up: ## Start the production stack (detached)
	$(PROD) up -d

prod-down: ## Stop the production stack
	$(PROD) down

nginx-test: ## Lint the nginx config via a transient nginx container
	docker run --rm \
		-v "$(CURDIR)/nginx/nginx.conf:/etc/nginx/nginx.conf:ro" \
		-v "$(CURDIR)/nginx/conf.d:/etc/nginx/conf.d:ro" \
		-v "$(CURDIR)/nginx/snippets:/etc/nginx/snippets:ro" \
		nginx:stable nginx -t

cdn-purge: ## Purge the ArvanCloud CDN cache (reads deploy/targets/arvan-write-key)
	bash deploy/arvan-purge.example.sh

deploy: ## Rsync artifacts to the origin, migrate, restart, purge CDN
	bash deploy/deploy.example.sh
