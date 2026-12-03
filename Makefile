.PHONY: help env up down restart logs ps build test shell-api shell-db clean

help:            ## Show available commands
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-10s %s\n", $$1, $$2}'

env:             ## Create .env from the example if it does not exist
	@test -f .env || (cp .env.example .env && echo "Created .env - change MONGO_PASSWORD")

up: env          ## Build images and start the stack in the background
	docker compose up -d --build

down:            ## Stop and remove containers (keeps the database volume)
	docker compose down

restart: down up ## Recreate the stack

logs:            ## Follow logs from all services
	docker compose logs -f --tail=100

ps:              ## Show containers and their health
	docker compose ps

build: env       ## Build images only
	docker compose build

test:            ## Run the end-to-end smoke test against the running stack
	./scripts/smoke-test.sh

shell-api:       ## Open a shell in the API container
	docker compose exec api sh

shell-db:        ## Open mongosh in the database container
	docker compose exec mongo sh -c 'mongosh -u "$$MONGO_INITDB_ROOT_USERNAME" -p "$$MONGO_INITDB_ROOT_PASSWORD"'

clean:           ## Remove containers, volumes and built images (deletes data)
	docker compose down -v --rmi local
