#!/bin/bash
# =============================================================================
# setup.sh — Установка сервисов и настройка UFW
# Курсовая работа: «Обзор и сравнительные характеристики программных МЭ»
# Автор: Кореновский М.В. | КФУ | 2025
#
# Среда: Ubuntu Server 24.04 LTS (чистая установка)
# Использование: sudo ./setup.sh
# =============================================================================

set -e  # остановить выполнение при ошибке

# ─── Цвета для вывода ────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info()    { echo -e "${BLUE}[INFO]${NC}  $1"; }
log_ok()      { echo -e "${GREEN}[OK]${NC}    $1"; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC}  $1"; }
log_section() { echo -e "\n${BLUE}═══════════════════════════════════════${NC}"; \
                echo -e "${BLUE}  $1${NC}"; \
                echo -e "${BLUE}═══════════════════════════════════════${NC}"; }

# ─── Проверка прав ───────────────────────────────────────────────────────────
if [[ $EUID -ne 0 ]]; then
    echo -e "${RED}[ERROR]${NC} Скрипт требует прав суперпользователя. Запустите: sudo ./setup.sh"
    exit 1
fi

log_section "Шаг 1 / 4 — Обновление пакетной базы"

apt update -q
apt upgrade -y -q
log_ok "Пакеты обновлены"

# ─── Установка сервисов ───────────────────────────────────────────────────────
log_section "Шаг 2 / 4 — Установка сервисов"

log_info "Устанавливаем Nginx, PostgreSQL, nmap..."
apt install -y nginx postgresql nmap -q

# Убедимся что сервисы запущены
systemctl enable --now nginx
systemctl enable --now postgresql

log_ok "Nginx запущен:       $(systemctl is-active nginx)"
log_ok "PostgreSQL запущен:  $(systemctl is-active postgresql)"

# ─── Сканирование ДО UFW ─────────────────────────────────────────────────────
log_section "Шаг 3 / 4 — Сканирование портов ДО включения UFW"

# Определяем IP адрес интерфейса Host-only (обычно enp0s8 в VirtualBox)
IFACE_IP=$(ip -4 addr show scope global | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | tail -1)

log_info "IP адрес ВМ: $IFACE_IP"
log_info "Запускаем nmap localhost (имитация внешнего сканирования)..."

echo ""
echo "┌─── Результат nmap ДО UFW ──────────────────────────────────────────┐"
nmap -sV --open localhost 2>/dev/null | grep -E "PORT|open|Nmap scan|Host is"
echo "└────────────────────────────────────────────────────────────────────┘"
echo ""

# Сохраняем вывод в файл
nmap -sV -p 22,80,443,5432 localhost > /tmp/scan_before.txt 2>&1
log_ok "Результат сохранён в /tmp/scan_before.txt"

# ─── Настройка UFW ───────────────────────────────────────────────────────────
log_section "Шаг 4 / 4 — Настройка UFW"

log_info "Устанавливаем политики по умолчанию..."

# Сбрасываем UFW до дефолтного состояния (на случай повторного запуска)
ufw --force reset > /dev/null 2>&1

ufw default deny incoming
log_ok "По умолчанию: входящий трафик — запрещён"

ufw default allow outgoing
log_ok "По умолчанию: исходящий трафик — разрешён"

log_info "Добавляем разрешающие правила..."

ufw allow 22/tcp   > /dev/null
log_ok "Разрешён порт 22/tcp  (SSH)"

ufw allow 80/tcp   > /dev/null
log_ok "Разрешён порт 80/tcp  (HTTP)"

ufw allow 443/tcp  > /dev/null
log_ok "Разрешён порт 443/tcp (HTTPS)"

# Активируем UFW без интерактивного запроса
ufw --force enable > /dev/null
log_ok "UFW активирован"

echo ""
echo "┌─── Текущие правила UFW ────────────────────────────────────────────┐"
ufw status verbose
echo "└────────────────────────────────────────────────────────────────────┘"
echo ""

# ─── Сканирование ПОСЛЕ UFW ──────────────────────────────────────────────────
log_info "Запускаем nmap localhost (имитация внешнего сканирования после UFW)..."
echo ""
echo "┌─── Результат nmap ПОСЛЕ UFW ───────────────────────────────────────┐"
nmap -sV --open localhost 2>/dev/null | grep -E "PORT|open|filtered|Nmap scan|Host is"
echo "└────────────────────────────────────────────────────────────────────┘"
echo ""

# Сохраняем вывод в файл
nmap -sV -p 22,80,443,5432 localhost > /tmp/scan_after.txt 2>&1
log_ok "Результат сохранён в /tmp/scan_after.txt"

# ─── Итог ────────────────────────────────────────────────────────────────────
log_section "Готово"

echo -e "Настройка завершена. Проверь результаты:"
echo -e "  ${YELLOW}До UFW:${NC}    cat /tmp/scan_before.txt"
echo -e "  ${YELLOW}После UFW:${NC} cat /tmp/scan_after.txt"
echo ""
echo -e "Проверка блокировки PostgreSQL (с хостовой машины):"
echo -e "  ${YELLOW}psql -h $IFACE_IP -U postgres${NC}"
echo -e "  Ожидаемый результат: Connection timed out"
echo ""
echo -e "Проверка что PostgreSQL работает локально:"
echo -e "  ${YELLOW}sudo -u postgres psql -c \"SELECT version();\"${NC}"
echo ""
