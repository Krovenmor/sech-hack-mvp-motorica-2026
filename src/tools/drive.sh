#!/usr/bin/env bash
# Ассеты (src/client/assets) ↔ общая папка на Google Drive через rclone.
#
#   drive.sh setup [ссылка или id папки]  один раз на машину: вход в Google в браузере;
#                                         повторно — обновить remote (например, свой client_id)
#   drive.sh pull                         Drive → локально
#   drive.sh push                         локально → Drive
#   drive.sh status                       чем отличаются, ничего не копирует
#
# Копирование без удаления: файл, удалённый с одной стороны, на другой остаётся. Так push
# не сотрёт то, что художник только что залил, а pull — твою работу. Файл, который на той
# стороне новее, не перезаписывается. Удалять и переименовывать на Drive — руками.
# Мусор (.DS_Store и т. п.) отсекает drive-filter.txt.
#
# Переменные: DRY=1 — только показать, что будет скопировано; DRIVE_REMOTE — имя remote
# в rclone (navseruki); DRIVE_DIR — папка внутри общей (по умолчанию сама общая папка).
# Свой OAuth-клиент Google (README, «Свой client_id»): DRIVE_CLIENT_ID и DRIVE_CLIENT_SECRET —
# в окружении или в src/tools/drive.local (в git не попадает). Без него rclone ходит через
# общий клиент с квотой на всех: Drive отвечает «Rate limit exceeded» и тормозит.
set -euo pipefail

# Общая папка ассетов: id из ссылки drive.google.com/drive/folders/<id>. Папка приватная —
# id без доступа к ней ничего не даёт, поэтому хранится здесь.
FOLDER_ID="1oigPrKyiQFqHe9l52VjGKGQugxRlp5pL"

TOOLS="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$TOOLS/../.." && pwd)"
ASSETS="${DRIVE_ASSETS:-$ROOT/src/client/assets}"
REMOTE="${DRIVE_REMOTE:-navseruki}"
TARGET="$REMOTE:${DRIVE_DIR:-}"
FILTER="$TOOLS/drive-filter.txt"
if [[ -f "$TOOLS/drive.local" ]]; then
	# shellcheck source=/dev/null
	source "$TOOLS/drive.local"
fi
# Меньше запросов к Drive API: список — одним запросом, время изменения папкам не ставим
# (по запросу на каждую папку). На общем клиенте rclone холостой push — 18 с вместо 2.
API_FLAGS=(--fast-list --no-update-dir-modtime)

fail() {
	echo "drive: $*" >&2
	exit 1
}

need_rclone() {
	command -v rclone >/dev/null 2>&1 && return
	fail "нужен rclone: brew install rclone (macOS), sudo apt install rclone (Linux), https://rclone.org/install/"
}

need_remote() {
	rclone listremotes | grep -qx "$REMOTE:" && return
	fail "remote «${REMOTE}» не настроен: make drive-setup"
}

# Только новое и изменённое (по размеру и времени изменения), без удаления; файл, который
# на стороне назначения новее, не трогаем (--update).
copy() {
	local flags=("${API_FLAGS[@]}" --filter-from "$FILTER" --update -v)
	if [[ -t 1 ]]; then
		flags+=(--progress)
	else
		flags+=(--stats 10s --stats-one-line)
	fi
	if [[ "${DRY:-}" == 1 ]]; then
		flags+=(--dry-run)
	fi
	rclone copy "$1" "$2" "${flags[@]}"
}

setup() {
	local folder="${1:-$FOLDER_ID}"
	[[ -n "$folder" ]] || fail "не задана папка: впиши FOLDER_ID в src/tools/drive.sh или make drive-setup DRIVE_FOLDER=<ссылка>"
	# https://drive.google.com/drive/folders/<id>?usp=sharing → <id>
	local id="${folder##*/folders/}"
	id="${id%%[?/]*}"
	local auth=()
	if [[ -n "${DRIVE_CLIENT_ID:-}" ]]; then
		auth=(client_id="$DRIVE_CLIENT_ID" client_secret="${DRIVE_CLIENT_SECRET:-}")
	else
		echo "drive: свой client_id не задан — общий клиент rclone медленный и отключается в 2026 (README, «Свой client_id»)"
	fi
	echo "drive: откроется браузер — войди в Google-аккаунт, у которого есть доступ к папке"
	# Пустой массив в bash 3.2 при set -u — «unbound variable», отсюда ${auth[@]+…}.
	if rclone listremotes | grep -qx "$REMOTE:"; then
		rclone config update "$REMOTE" root_folder_id="$id" skip_gdocs=true ${auth[@]+"${auth[@]}"} >/dev/null
	else
		rclone config create "$REMOTE" drive scope=drive root_folder_id="$id" skip_gdocs=true ${auth[@]+"${auth[@]}"} >/dev/null
	fi
	echo "drive: готово, на Drive сейчас:"
	rclone lsf "$REMOTE:" --max-depth 1
}

status() {
	echo "drive: сравниваю $ASSETS и $TARGET (по содержимому)…"
	local report
	report="$(rclone check "$ASSETS" "$TARGET" "${API_FLAGS[@]}" --filter-from "$FILTER" --combined - 2>/dev/null || true)"
	local only_local only_drive differ
	# rclone check --combined: «+» — только в источнике (локально), «-» — только на Drive.
	only_local="$(grep '^+ ' <<<"$report" | cut -c3- || true)"
	only_drive="$(grep '^- ' <<<"$report" | cut -c3- || true)"
	differ="$(grep '^\* ' <<<"$report" | cut -c3- || true)"
	if [[ -z "$only_local$only_drive$differ" ]]; then
		echo "drive: всё совпадает"
		return
	fi
	[[ -n "$only_local" ]] && printf 'только локально (уйдёт при push):\n%s\n' "$(sed 's/^/  /' <<<"$only_local")"
	[[ -n "$only_drive" ]] && printf 'только на Drive (придёт при pull):\n%s\n' "$(sed 's/^/  /' <<<"$only_drive")"
	[[ -n "$differ" ]] && printf 'отличаются (победит более новый):\n%s\n' "$(sed 's/^/  /' <<<"$differ")"
	return 0
}

need_rclone
case "${1:-}" in
	setup)
		setup "${2:-}"
		;;
	pull)
		need_remote
		mkdir -p "$ASSETS"
		copy "$TARGET" "$ASSETS"
		;;
	push)
		need_remote
		[[ -d "$ASSETS" ]] || fail "нет папки $ASSETS"
		copy "$ASSETS" "$TARGET"
		;;
	status)
		need_remote
		status
		;;
	*)
		sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
		exit 1
		;;
esac
