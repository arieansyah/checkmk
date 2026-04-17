# =============================================================================
# Makefile - Helper perintah Checkmk Docker
# Pakai: `make help` untuk melihat semua perintah.
# =============================================================================

SHELL := /bin/bash
include .env
export

CMK_CONTAINER ?= $(CMK_CONTAINER_NAME)
CMK_SITE      ?= $(CMK_SITE)

.PHONY: help init up down restart logs status shell site-shell \
        password url agent-linux agent-windows backup clean pull update

help: ## Tampilkan daftar perintah
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
	  awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

init: ## Buat .env dari template jika belum ada
	@test -f .env || cp .env.example .env
	@mkdir -p backups
	@touch backups/.gitkeep
	@echo "OK. Edit .env lalu jalankan: make up"

up: ## Jalankan Checkmk (docker compose up -d)
	docker compose up -d
	@echo ""
	@echo "Menunggu Checkmk siap..."
	@sleep 10
	@$(MAKE) --no-print-directory url

down: ## Hentikan Checkmk (container dihapus, volume aman)
	docker compose down

restart: ## Restart container
	docker compose restart

logs: ## Tail log container
	docker compose logs -f --tail=200

status: ## Status OMD site
	docker exec -it $(CMK_CONTAINER) omd status $(CMK_SITE)

shell: ## Shell root di container
	docker exec -it $(CMK_CONTAINER) bash

site-shell: ## Shell sebagai user site (cmk)
	docker exec -it -u $(CMK_SITE) $(CMK_CONTAINER) bash

password: ## Reset password user cmkadmin (pakai CMK_PASSWORD dari .env)
	docker exec -it $(CMK_CONTAINER) \
	  htpasswd -b /omd/sites/$(CMK_SITE)/etc/htpasswd cmkadmin "$(CMK_PASSWORD)"
	@echo "Password cmkadmin telah direset."

url: ## Tampilkan URL & kredensial
	@HOST=$$(hostname -I 2>/dev/null | awk '{print $$1}'); \
	 [ -z "$$HOST" ] && HOST=localhost; \
	 echo "============================================="; \
	 echo " Checkmk Web UI : http://$$HOST:$(CMK_HTTP_PORT)/$(CMK_SITE)/"; \
	 echo " Username       : cmkadmin"; \
	 echo " Password       : lihat di .env (CMK_PASSWORD)"; \
	 echo "============================================="

agent-linux: ## Download paket agent Linux (.deb & .rpm) ke ./agents/
	@mkdir -p agents
	docker cp $(CMK_CONTAINER):/omd/sites/$(CMK_SITE)/var/check_mk/agents/check-mk-agent_$$(docker exec $(CMK_CONTAINER) omd version -b 2>/dev/null | head -1)-1_all.deb agents/ 2>/dev/null || \
	docker exec $(CMK_CONTAINER) bash -c "ls /omd/sites/$(CMK_SITE)/var/check_mk/agents/*.deb" | \
	  xargs -I{} docker cp $(CMK_CONTAINER):{} agents/
	docker exec $(CMK_CONTAINER) bash -c "ls /omd/sites/$(CMK_SITE)/var/check_mk/agents/*.rpm" | \
	  xargs -I{} docker cp $(CMK_CONTAINER):{} agents/
	@echo "Paket agent disalin ke ./agents/"

agent-windows: ## Download agent Windows (.msi) ke ./agents/
	@mkdir -p agents
	docker exec $(CMK_CONTAINER) bash -c "ls /omd/sites/$(CMK_SITE)/var/check_mk/agents/windows/check_mk_agent*.msi" | \
	  xargs -I{} docker cp $(CMK_CONTAINER):{} agents/
	@echo "Agent Windows (.msi) disalin ke ./agents/"

backup: ## Buat backup ke ./backups/
	@mkdir -p backups
	docker exec -u $(CMK_SITE) $(CMK_CONTAINER) \
	  omd backup /backups/$(CMK_SITE)-$$(date +%Y%m%d-%H%M%S).tar.gz
	@ls -lh backups/ | tail -5

pull: ## Pull image terbaru
	docker compose pull

update: pull ## Upgrade Checkmk (pull image baru lalu recreate)
	docker compose up -d
	@echo "Checkmk di-update. Cek: make status"

clean: ## HATI-HATI: hapus container + semua volume (data hilang!)
	@read -p "Yakin hapus SEMUA data Checkmk? (ketik YES): " ans; \
	 [ "$$ans" = "YES" ] && docker compose down -v || echo "Dibatalkan."
