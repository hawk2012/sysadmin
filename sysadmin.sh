#!/usr/bin/env bash
#
# sysadmin.sh — универсальный скрипт администрирования Linux
# 16 групп: пакеты, службы, пользователи, ФС, диски/LVM/RAID, файлы,
# права, сеть, процессы, ядро/железо, логи, безопасность, обслуживание,
# Docker, веб-серверы, базы данных.
# Автоопределение root/sudo и пакетного менеджера (apt/dnf/zypper/pacman/apk).
# Запуск: ./sysadmin.sh   (или bash sysadmin.sh)

set -o pipefail

# ================= ОКРУЖЕНИЕ =================

if [ "$(id -u)" -eq 0 ]; then
    SUDO=""; WHO="root"
else
    command -v sudo >/dev/null 2>&1 || { echo "Нет ни root, ни sudo — выполнение невозможно."; exit 1; }
    SUDO="sudo"; WHO="sudo"
fi

detect_pm() {
    if command -v apt-get >/dev/null 2>&1;  then PM="apt"
    elif command -v dnf >/dev/null 2>&1;    then PM="dnf"
    elif command -v zypper >/dev/null 2>&1; then PM="zypper"
    elif command -v pacman >/dev/null 2>&1; then PM="pacman"
    elif command -v apk >/dev/null 2>&1;    then PM="apk"
    else PM="unknown"; fi
}
detect_pm

pm_install() {
    case "$PM" in
        apt)    $SUDO apt-get install -y "$@" ;;
        dnf)    $SUDO dnf install -y "$@" ;;
        zypper) $SUDO zypper install -y "$@" ;;
        pacman) $SUDO pacman -S --noconfirm --needed "$@" ;;
        apk)    $SUDO apk add "$@" ;;
        *) echo "Пакетный менеджер не определён"; return 1 ;;
    esac
}
pm_remove() {
    case "$PM" in
        apt)    $SUDO apt-get remove -y "$@" ;;
        dnf)    $SUDO dnf remove -y "$@" ;;
        zypper) $SUDO zypper remove -y "$@" ;;
        pacman) $SUDO pacman -R --noconfirm "$@" ;;
        apk)    $SUDO apk del "$@" ;;
        *) echo "Пакетный менеджер не определён"; return 1 ;;
    esac
}
pm_search() {
    case "$PM" in
        apt)    apt-cache search "$@" ;;
        dnf)    dnf search "$@" ;;
        zypper) zypper search "$@" ;;
        pacman) pacman -Ss "$@" ;;
        apk)    apk search -v "$@" ;;
        *) echo "Пакетный менеджер не определён"; return 1 ;;
    esac
}

pause() { read -rp "Нажмите Enter, чтобы продолжить..." _; }
ask()   { read -rp "$1" REPLY; }

confirm() {
    read -rp "$1 [y/N]: " A
    [ "$A" = "y" ] || [ "$A" = "Y" ]
}

need() {
    if ! command -v "$1" >/dev/null 2>&1; then
        echo "Утилита '$1' не установлена. Установите её пакетом (обычно: $1)."
        pause; return 1
    fi
    return 0
}

run() {
    echo; echo "--- Выполняется ---"
    eval "$@"
    local rc=$?
    echo "--- Код возврата: $rc ---"
    pause
}

# ================= 1. ПАКЕТЫ =================

menu_packages() {
    while true; do
        cat <<'EOF'

=== ПАКЕТЫ ===
 1) Обновить систему
 2) Установить пакет
 3) Удалить пакет
 4) Поиск пакета
 5) Список установленных пакетов
 6) Информация о пакете
 7) Очистить кэш
 8) Автоудаление зависимостей
 9) Список доступных обновлений
10) Найти пакет, которому принадлежит файл
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1)  case "$PM" in
                    apt)    run "$SUDO apt-get update && $SUDO apt-get upgrade -y" ;;
                    dnf)    run "$SUDO dnf upgrade -y" ;;
                    zypper) run "$SUDO zypper update -y" ;;
                    pacman) run "$SUDO pacman -Syu --noconfirm" ;;
                    apk)    run "$SUDO apk update && $SUDO apk upgrade" ;;
                    *) echo "—"; pause ;;
                esac ;;
            2)  ask "Имя пакета: "; [ -n "$REPLY" ] && run "pm_install \"$REPLY\"" ;;
            3)  ask "Имя пакета: "; [ -n "$REPLY" ] && run "pm_remove \"$REPLY\"" ;;
            4)  ask "Шаблон: "; run "pm_search \"$REPLY\" | head -30" ;;
            5)  case "$PM" in
                    apt)    run "dpkg -l | grep '^ii' | awk '{print \$2}' | head -60" ;;
                    dnf)    run "dnf list installed | tail -n +2 | head -60" ;;
                    zypper) run "rpm -qa | head -60" ;;
                    pacman) run "pacman -Q | head -60" ;;
                    apk)    run "apk info | head -60" ;;
                esac ;;
            6)  ask "Имя пакета: "
                case "$PM" in
                    apt)    run "apt-cache show \"$REPLY\" | head -30" ;;
                    dnf)    run "dnf info \"$REPLY\"" ;;
                    zypper) run "zypper info \"$REPLY\"" ;;
                    pacman) run "pacman -Si \"$REPLY\"" ;;
                    apk)    run "apk info -a \"$REPLY\" | head -30" ;;
                esac ;;
            7)  case "$PM" in
                    apt)    run "$SUDO apt-get clean" ;;
                    dnf)    run "$SUDO dnf clean all" ;;
                    zypper) run "$SUDO zypper clean" ;;
                    pacman) run "$SUDO pacman -Sc --noconfirm" ;;
                    apk)    run "$SUDO apk cache clean" ;;
                esac ;;
            8)  case "$PM" in
                    apt)    run "$SUDO apt-get autoremove -y" ;;
                    dnf)    run "$SUDO dnf autoremove -y" ;;
                    pacman) run "pacman -Qtdq >/dev/null 2>&1 && $SUDO pacman -Rns \$(pacman -Qtdq) --noconfirm || echo 'Сирот нет'" ;;
                    apk)    echo "Для apk автозависимости неактуальны"; pause ;;
                esac ;;
            9)  case "$PM" in
                    apt)    run "apt list --upgradable 2>/dev/null | head -40" ;;
                    dnf)    run "dnf check-update | head -40" ;;
                    zypper) run "zypper list-updates | head -40" ;;
                    pacman) run "checkupdates 2>/dev/null | head -40 || echo 'Пакет pacman-contrib не установлен'" ;;
                    apk)    run "apk version -l '<' | head -40" ;;
                esac ;;
            10) ask "Полный путь к файлу: "
                case "$PM" in
                    apt)    run "dpkg -S \"$REPLY\"" ;;
                    dnf)    run "rpm -qf \"$REPLY\"" ;;
                    zypper) run "rpm -qf \"$REPLY\"" ;;
                    pacman) run "pacman -Qo \"$REPLY\"" ;;
                    apk)    run "apk info -W \"$REPLY\"" ;;
                esac ;;
            0) return ;;
        esac
    done
}

# ================= 2. СЛУЖБЫ И ТАЙМЕРЫ =================

menu_services() {
    while true; do
        cat <<'EOF'

=== СЛУЖБЫ ===
 1) Статус службы
 2) Запустить / Остановить / Перезапустить
 3) Включить автозапуск (enable --now)
 4) Отключить автозапуск (disable --now)
 5) Маскировать службу
 6) Список всех служб
 7) Упавшие службы
 8) Журнал службы
 9) Слежение за журналом службы (-f)
10) Список таймеров
11) Статус таймера
12) Запустить таймер вручную
13) Дерево зависимостей службы
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1)  ask "Имя службы: "; run "systemctl status \"$REPLY\" --no-pager -l" ;;
            2)  ask "Имя службы: "; SVC="$REPLY"
                ask "Действие [start/stop/restart/reload]: "; ACT="${REPLY:-restart}"
                run "$SUDO systemctl $ACT \"$SVC\"" ;;
            3)  ask "Имя службы: "; run "$SUDO systemctl enable --now \"$REPLY\"" ;;
            4)  ask "Имя службы: "; run "$SUDO systemctl disable --now \"$REPLY\"" ;;
            5)  ask "Имя службы: "; run "$SUDO systemctl mask \"$REPLY\"" ;;
            6)  run "systemctl list-units --type=service --all --no-pager | head -60" ;;
            7)  run "systemctl --failed --no-pager" ;;
            8)  ask "Имя службы: "; run "journalctl -u \"$REPLY\" -n 60 --no-pager" ;;
            9)  ask "Имя службы: "; echo "Для выхода Ctrl+C"; run "journalctl -u \"$REPLY\" -f --no-pager" ;;
            10) run "systemctl list-timers --all --no-pager" ;;
            11) ask "Имя таймера: "; run "systemctl status \"$REPLY\" --no-pager" ;;
            12) ask "Имя таймера: "; run "$SUDO systemctl start \"$REPLY\"" ;;
            13) ask "Имя службы: "; run "systemctl list-dependencies \"$REPLY\" --no-pager" ;;
            0) return ;;
        esac
    done
}

# ================= 3. ПОЛЬЗОВАТЕЛИ И ГРУППЫ =================

menu_users() {
    while true; do
        cat <<'EOF'

=== ПОЛЬЗОВАТЕЛИ И ГРУППЫ ===
 1) Список пользователей
 2) Создать пользователя
 3) Удалить пользователя
 4) Задать/сменить пароль
 5) Добавить в группу sudo/wheel
 6) Добавить в произвольную группу
 7) Состав групп пользователя (id)
 8) Создать группу
 9) Удалить группу
10) Заблокировать / Разблокировать учётную запись
11) Сменить оболочку (shell)
12) Информация о пароле (chage)
13) Активные сессии (who/last)
14) Список групп системы
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1)  run "awk -F: '\$3 >= 1000 && \$3 < 65000 {print \$1, \$3, \$6, \$7}' /etc/passwd" ;;
            2)  ask "Имя пользователя: "; U="$REPLY"
                run "$SUDO useradd -m -s \$(command -v bash || echo /bin/sh) \"$U\" && echo 'Создан. Задайте пароль п.4'" ;;
            3)  ask "Имя пользователя: "; U="$REPLY"
                if confirm "Удалить пользователя $U вместе с домашним каталогом?"; then run "$SUDO userdel -r \"$U\""; fi ;;
            4)  ask "Имя пользователя: "; run "$SUDO passwd \"$REPLY\"" ;;
            5)  ask "Имя пользователя: "
                if getent group sudo >/dev/null; then G=sudo
                elif getent group wheel >/dev/null; then G=wheel
                else echo "Группа sudo/wheel не найдена"; pause; G=""; fi
                [ -n "$G" ] && run "$SUDO usermod -aG \"$G\" \"$REPLY\"" ;;
            6)  ask "Пользователь: "; U="$REPLY"; ask "Группа: "; run "$SUDO usermod -aG \"$REPLY\" \"$U\"" ;;
            7)  ask "Пользователь: "; run "id \"$REPLY\"" ;;
            8)  ask "Имя группы: "; run "$SUDO groupadd \"$REPLY\"" ;;
            9)  ask "Имя группы: "; run "$SUDO groupdel \"$REPLY\"" ;;
            10) ask "Имя пользователя: "; U="$REPLY"
                ask "[L]ock или [U]nlock: "
                case "$REPLY" in
                    [Ll]*) run "$SUDO usermod -L \"$U\"" ;;
                    [Uu]*) run "$SUDO usermod -U \"$U\"" ;;
                esac ;;
            11) ask "Пользователь: "; U="$REPLY"; ask "Оболочка (например /bin/bash): "; run "$SUDO usermod -s \"$REPLY\" \"$U\"" ;;
            12) ask "Пользователь: "; run "$SUDO chage -l \"$REPLY\"" ;;
            13) run "who && echo --- && last -n 20" ;;
            14) run "getent group | head -40" ;;
            0) return ;;
        esac
    done
}

# ================= 4. МОНТИРОВАНИЕ ФС =================

menu_mount() {
    while true; do
        cat <<'EOF'

=== МОНТИРОВАНИЕ ФС ===
 1) Свободное место (df -h)
 2) Inodes (df -i)
 3) Все точки монтирования (findmnt)
 4) Блочные устройства (lsblk)
 5) Смонтировать устройство
 6) Отмонтировать
 7) Перемонтировать в read-only / read-write
 8) Bind-монтирование
 9) Добавить запись в /etc/fstab
10) Проверить fstab (mount -fav)
11) Смонтировать всё по fstab (mount -a)
12) Создать и подключить swap-файл
13) Включить/выключить swap
14) Монтировать NFS
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1) run "df -hT" ;;
            2) run "df -i" ;;
            3) run "findmnt --list | head -40" ;;
            4) run "lsblk -o NAME,SIZE,TYPE,FSTYPE,UUID,MOUNTPOINT" ;;
            5)  ask "Устройство (например /dev/sdb1): "; DEV="$REPLY"
                ask "Точка монтирования: "; MP="$REPLY"
                ask "Тип ФС [ext4]: "; FS="${REPLY:-ext4}"
                ask "Опции [defaults]: "; OPT="${REPLY:-defaults}"
                run "$SUDO mkdir -p \"$MP\" && $SUDO mount -t \"$FS\" -o \"$OPT\" \"$DEV\" \"$MP\"" ;;
            6) ask "Точка монтирования: "; run "$SUDO umount \"$REPLY\"" ;;
            7) ask "Точка монтирования: "; MP="$REPLY"
               ask "[ro] или [rw]: "
               case "$REPLY" in ro) run "$SUDO mount -o remount,ro \"$MP\"" ;; rw) run "$SUDO mount -o remount,rw \"$MP\"" ;; esac ;;
            8) ask "Источник: "; SRC="$REPLY"; ask "Точка монтирования: "; run "$SUDO mkdir -p \"$REPLY\" && $SUDO mount --bind \"$SRC\" \"$REPLY\"" ;;
            9)  ask "Устройство или UUID: "; DEV="$REPLY"
                ask "Точка монтирования: "; MP="$REPLY"
                ask "Тип ФС: "; FS="$REPLY"
                ask "Опции [defaults]: "; OPT="${REPLY:-defaults}"
                run "$SUDO bash -c \"echo '$DEV $MP $FS $OPT 0 2' >> /etc/fstab\" && tail -3 /etc/fstab" ;;
            10) run "$SUDO mount -fav 2>&1; findmnt --verify 2>/dev/null || true" ;;
            11) run "$SUDO mount -a -v" ;;
            12) ask "Путь к swap-файлу [по умолчанию /swapfile]: "; SF="${REPLY:-/swapfile}"
                ask "Размер (например 2G): "; SZ="$REPLY"
                if confirm "Создать swap $SZ в $SF?"; then
                    run "$SUDO fallocate -l \"$SZ\" \"$SF\" && $SUDO chmod 600 \"$SF\" && $SUDO mkswap \"$SF\" && $SUDO swapon \"$SF\" && free -h"
                fi ;;
            13) run "free -h | grep -i swap; echo ---; swapon --show" ;;
            14) ask "Источник (server:/path): "; SRC="$REPLY"; ask "Точка монтирования: "
                if need mount.nfs; then run "$SUDO mkdir -p \"$REPLY\" && $SUDO mount -t nfs \"$SRC\" \"$REPLY\""; fi ;;
            0) return ;;
        esac
    done
}

# ================= 5. ДИСКИ, РАЗДЕЛЫ, LVM, RAID =================

menu_disks() {
    while true; do
        cat <<'EOF'

=== ДИСКИ И РАЗДЕЛЫ ===
 1) Блочные устройства (lsblk)
 2) UUID и типы ФС (blkid)
 3) Таблица разделов (fdisk -l / parted)
 4) Создать файловую систему (mkfs)  [опасно]
 5) Проверка файловой системы (fsck)
 6) SMART-статус диска
 7) Проверка поверхности (badblocks)
 8) Скорость чтения диска (hdparm)
 9) Клонирование диска/раздела (dd)  [опасно]
10) LVM: обзор
11) LVM: создать VG и LV
12) LVM: расширить LV и ФС
13) RAID (mdadm): статус и детали
14) Изменить метку диска
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1) run "lsblk -o NAME,SIZE,TYPE,FSTYPE,UUID,MOUNTPOINT,MODEL" ;;
            2) run "$SUDO blkid" ;;
            3) if command -v parted >/dev/null 2>&1; then run "$SUDO parted -l"; else run "$SUDO fdisk -l"; fi ;;
            4)  ask "Устройство (например /dev/sdb1): "; DEV="$REPLY"
                ask "Тип ФС [ext4/ext3/xfs/vfat/ntfs]: "; FS="${REPLY:-ext4}"
                echo "!!! ВСЕ ДАННЫЕ НА $DEV БУДУТ УНИЧТОЖЕНЫ !!!"
                if confirm "Точно создать $FS на $DEV?"; then run "$SUDO mkfs -t \"$FS\" -F \"$DEV\""; fi ;;
            5) ask "Устройство (не смонтированное): "; run "$SUDO fsck -y \"$REPLY\"" ;;
            6) ask "Диск (например /dev/sda): "
               if need smartctl; then run "$SUDO smartctl -H -A \"$REPLY\""; fi ;;
            7) ask "Диск (НЕ смонтированный!): "; DEV="$REPLY"
               echo "Полная проверка поверхности $DEV может занять часы."
               if need badblocks && confirm "Запустить проверку $DEV?"; then run "$SUDO badblocks -sv \"$DEV\""; fi ;;
            8) ask "Диск: "; if need hdparm; then run "$SUDO hdparm -Tt \"$REPLY\""; fi ;;
            9)  ask "Источник (if): "; SRC="$REPLY"
                ask "Приёмник (of): "; DST="$REPLY"
                echo "!!! ДАННЫЕ НА $DST БУДУТ ПЕРЕЗАПИСАНЫ !!!"
                if confirm "Клонировать $SRC -> $DST?"; then run "$SUDO dd if=\"$SRC\" of=\"$DST\" bs=4M status=progress conv=fsync"; fi ;;
            10) run "$SUDO pvs 2>/dev/null; echo ---; $SUDO vgs 2>/dev/null; echo ---; $SUDO lvs 2>/dev/null || echo 'LVM не установлен (пакет lvm2)'" ;;
            11) ask "Диск/раздел для PV (например /dev/sdb1): "; PV="$REPLY"
                ask "Имя VG: "; VG="$REPLY"
                ask "Имя LV: "; LV="$REPLY"
                ask "Размер LV (например 10G): "; SZ="$REPLY"
                run "$SUDO pvcreate \"$PV\" && $SUDO vgcreate \"$VG\" \"$PV\" && $SUDO lvcreate -L \"$SZ\" -n \"$LV\" \"$VG\" && $SUDO lvs" ;;
            12) ask "Путь LV (например /dev/vg0/data): "; LV="$REPLY"
                ask "Добавить объём (например +5G или 100%FREE): "; SZ="$REPLY"
                run "$SUDO lvextend -r -L \"$SZ\" \"$LV\"" ;;
            13) if need mdadm; then run "cat /proc/mdstat; echo ---; $SUDO mdadm --detail /dev/md* 2>/dev/null || echo 'RAID-массивов нет'"; fi ;;
            14) ask "Устройство: "; DEV="$REPLY"; ask "Новая метка: "; LBL="$REPLY"
                run "$SUDO e2label \"$DEV\" \"$LBL\" 2>/dev/null || $SUDO xfs_admin -L \"$LBL\" \"$DEV\" 2>/dev/null || echo 'Поддерживаются ext*/xfs'" ;;
            0) return ;;
        esac
    done
}

# ================= 6. ФАЙЛЫ И КАТАЛОГИ =================

menu_files() {
    while true; do
        cat <<'EOF'

=== ФАЙЛЫ И КАТАЛОГИ ===
 1) Содержимое каталога
 2) Дерево каталога
 3) Просмотр файла (head/tail/cat/следить)
 4) Тип и метаданные файла (file/stat)
 5) Создать файл / каталог
 6) Копировать файл или каталог
 7) Копировать на удалённый хост (scp/rsync)
 8) Переместить / переименовать
 9) Удалить  [опасно]
10) Безопасное удаление (shred)
11) Найти файл по имени
12) Найти по содержимому (grep -r)
13) Найти большие файлы
14) Найти старые файлы
15) Архивировать (tar)
16) Распаковать (tar)
17) zip / unzip
18) Контрольные суммы (md5/sha256)
19) Сравнить файлы (diff)
20) Размер и статистика каталога
21) Жёсткая / символическая ссылка
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1)  ask "Каталог [.]: "; DIR="${REPLY:-.}"
                ask "Показать скрытые? [y/N]: "
                case "$REPLY" in [yY]*) run "ls -lah \"$DIR\" | head -60";; *) run "ls -lh \"$DIR\" | head -60";; esac ;;
            2)  ask "Каталог [.]: "; DIR="${REPLY:-.}"
                if command -v tree >/dev/null 2>&1; then run "tree -L 2 -h \"$DIR\""; else run "find \"$DIR\" -maxdepth 2 | head -60"; fi ;;
            3)  ask "Файл: "; F="$REPLY"
                ask "[h]ead / [t]ail / [f]ollow / [c]at: "
                case "$REPLY" in
                    [Ff]*) echo "Для выхода Ctrl+C"; run "tail -f \"$F\"" ;;
                    [Tt]*) run "tail -30 \"$F\"" ;;
                    [Cc]*) run "cat \"$F\"" ;;
                    *)     run "head -30 \"$F\"" ;;
                esac ;;
            4)  ask "Файл: "; run "file \"$REPLY\" && stat \"$REPLY\"" ;;
            5)  ask "Путь: "; P="$REPLY"
                ask "[f]айл или [d]иректория: "
                case "$REPLY" in
                    [Dd]*) run "mkdir -p \"$P\"" ;;
                    *)     run "touch \"$P\"" ;;
                esac ;;
            6)  ask "Откуда: "; SRC="$REPLY"; ask "Куда: "; DST="$REPLY"
                run "cp -av \"$SRC\" \"$DST\"" ;;
            7)  ask "Откуда (файл или каталог): "; SRC="$REPLY"
                ask "user@host:/путь: "; DST="$REPLY"
                ask "[s]cp или [r]sync: "
                case "$REPLY" in
                    [Rr]*) run "rsync -avP \"$SRC\" \"$DST\"" ;;
                    *)     run "scp -r \"$SRC\" \"$DST\"" ;;
                esac ;;
            8)  ask "Откуда: "; SRC="$REPLY"; ask "Куда: "; DST="$REPLY"
                run "mv -v \"$SRC\" \"$DST\"" ;;
            9)  ask "Что удалить: "; P="$REPLY"
                echo "!!! Необратимо: $P !!!"
                if confirm "Удалить?"; then run "rm -rv \"$P\""; fi ;;
            10) ask "Файл: "; F="$REPLY"
                if need shred && confirm "Затереть $F безвозвратно?"; then run "$SUDO shred -vzu \"$F\""; fi ;;
            11) ask "Откуда искать [.]: "; DIR="${REPLY:-.}"
                ask "Имя (шаблон): "; PAT="$REPLY"
                run "find \"$DIR\" -name \"$PAT\" 2>/dev/null | head -40" ;;
            12) ask "Каталог: "; DIR="$REPLY"; ask "Текст: "; TXT="$REPLY"
                run "grep -rn -I \"$TXT\" \"$DIR\" 2>/dev/null | head -40" ;;
            13) ask "Каталог [/var]: "; DIR="${REPLY:-/var}"
                run "$SUDO find \"$DIR\" -type f -size +100M -exec ls -lh {} \; 2>/dev/null | head -20" ;;
            14) ask "Каталог: "; DIR="$REPLY"; ask "Старше N дней: "; D="$REPLY"
                run "find \"$DIR\" -type f -mtime +$D 2>/dev/null | head -40" ;;
            15) ask "Что архивировать: "; SRC="$REPLY"
                ask "Куда (например /tmp/backup.tar.gz): "; DST="$REPLY"
                run "tar -czf \"$DST\" -C \"\$(dirname \"$SRC\")\" \"\$(basename \"$SRC\")\" && ls -lh \"$DST\"" ;;
            16) ask "Архив: "; A="$REPLY"; ask "Куда распаковать [.]: "; DST="${REPLY:-.}"
                run "tar -xf \"$A\" -C \"$DST\" -v" ;;
            17) ask "[c]жать или [р]аспаковать zip: "
                case "$REPLY" in
                    [Cc]*) ask "Каталог: "; D="$REPLY"; ask "Имя архива.zip: "; if need zip; then run "zip -r \"$REPLY\" \"$D\""; fi ;;
                    *)     ask "Архив.zip: "; A="$REPLY"; ask "Куда [.]: "; if need unzip; then run "unzip -o \"$A\" -d \"${REPLY:-.}\""; fi ;;
                esac ;;
            18) ask "Файл: "; F="$REPLY"
                ask "[m]d5 или [s]ha256: "
                case "$REPLY" in
                    [Ss]*) run "sha256sum \"$F\"" ;;
                    *)     run "md5sum \"$F\"" ;;
                esac ;;
            19) ask "Файл 1: "; A="$REPLY"; ask "Файл 2: "; run "diff -u \"$A\" \"$REPLY\" | head -60" ;;
            20) ask "Каталог [.]: "; DIR="${REPLY:-.}"
                run "du -sh \"$DIR\" && echo --- && du -h --max-depth=1 \"$DIR\" 2>/dev/null | sort -rh | head -20" ;;
            21) ask "Цель: "; T="$REPLY"
                ask "[s]имволическая или [h]ардлинк: "
                case "$REPLY" in
                    [Hh]*) ask "Имя создаваемой ссылки: "; run "ln \"$T\" \"$REPLY\"" ;;
                    *)     ask "Имя создаваемой ссылки: "; run "ln -s \"$T\" \"$REPLY\"" ;;
                esac ;;
            0) return ;;
        esac
    done
}

# ================= 7. ПРАВА ДОСТУПА =================

menu_perms() {
    while true; do
        cat <<'EOF'

=== ПРАВА ДОСТУПА ===
 1) Посмотреть права (ls -l / stat)
 2) chmod (числовой или символьный)
 3) chmod рекурсивно на каталог
 4) chown (владелец:группа)
 5) chgrp (только группа)
 6) ACL: посмотреть (getfacl)
 7) ACL: выдать права (setfacl)
 8) Неизменяемый атрибут (chattr +i / -i)
 9) Найти SUID/SGID-файлы
10) Найти world-writable файлы
11) Текущая umask
12) Проверить sudoers (visudo -c)
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1) ask "Путь: "; run "ls -ld \"$REPLY\" && stat -c '%A %a %U:%G %n' \"$REPLY\"" ;;
            2) ask "Права (например 644 или u+x): "; MODE="$REPLY"
               ask "Путь: "; run "chmod -v \"$MODE\" \"$REPLY\"" ;;
            3)  ask "Права: "; MODE="$REPLY"
                ask "Каталог: "; D="$REPLY"
                ask "Рекурсивно [y/N]: "
                case "$REPLY" in
                    [Yy]*) run "$SUDO chmod -Rv \"$MODE\" \"$D\"" ;;
                    *)     run "$SUDO chmod -v \"$MODE\" \"$D\"" ;;
                esac ;;
            4)  ask "Владелец[:группа]: "; OWN="$REPLY"
                ask "Путь: "; P="$REPLY"
                ask "Рекурсивно [y/N]: "
                case "$REPLY" in
                    [Yy]*) run "$SUDO chown -Rv \"$OWN\" \"$P\"" ;;
                    *)     run "$SUDO chown -v \"$OWN\" \"$P\"" ;;
                esac ;;
            5)  ask "Группа: "; G="$REPLY"; ask "Путь: "; run "$SUDO chgrp \"$G\" \"$REPLY\"" ;;
            6)  if need getfacl; then run "getfacl \"$REPLY\""; fi ;;
            7)  ask "Путь: "; P="$REPLY"
                ask "Кому и что (например u:ivan:rx или g:devs:rwx): "; ACL="$REPLY"
                if need setfacl; then run "$SUDO setfacl -m \"$ACL\" \"$P\""; fi ;;
            8)  ask "Путь: "; P="$REPLY"
                ask "[+]i закрепить или [-]i освободить: "
                case "$REPLY" in
                    -i*) run "$SUDO chattr -i \"$P\"" ;;
                    *)   run "$SUDO chattr +i \"$P\"" ;;
                esac ;;
            9)  run "find / -xdev -perm -4000 -o -perm -2000 2>/dev/null | head -30" ;;
            10) run "$SUDO find /etc /tmp /var -xdev -type f -perm -002 2>/dev/null | head -20" ;;
            11) run "umask && umask -S" ;;
            12) run "$SUDO visudo -c && echo --- && grep -vE '^[[:space:]]*(#|$)' /etc/sudoers | head -20" ;;
            0) return ;;
        esac
    done
}

# ================= 8. СЕТЬ =================

menu_network() {
    while true; do
        cat <<'EOF'

=== СЕТЬ ===
 1) Интерфейсы и адреса (ip a)
 2) Таблица маршрутизации
 3) Слушаемые порты (ss -tulpn)
 4) Активные соединения
 5) ping
 6) DNS-запрос (dig/nslookup)
 7) Трассировка (mtr/traceroute)
 8) HTTP-запрос (curl, заголовки)
 9) Скачать файл (wget/curl)
10) Скорость загрузки
11) Сканировать порты хоста (nmap)
12) Сниффер пакетов (tcpdump)
13) DNS-серверы системы
14) Таблица ARP (ip neigh)
15) Открыть порт в firewall
16) Статус firewall
17) Редактировать /etc/hosts
18) Перезапустить сетевые службы
19) Статистика интерфейсов (ip -s)
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1) run "ip -brief address" ;;
            2) run "ip route show" ;;
            3) run "$SUDO ss -tulpn" ;;
            4) run "ss -tun state established" ;;
            5) ask "Хост [8.8.8.8]: "; run "ping -c 4 \"${REPLY:-8.8.8.8}\"" ;;
            6) ask "Домен: "
               if command -v dig >/dev/null 2>&1; then run "dig \"$REPLY\" +short"
               elif command -v nslookup >/dev/null 2>&1; then run "nslookup \"$REPLY\""
               else run "getent hosts \"$REPLY\""; fi ;;
            7) ask "Хост: "
               if command -v mtr >/dev/null 2>&1; then run "mtr -rw -c 10 \"$REPLY\""
               elif command -v traceroute >/dev/null 2>&1; then run "traceroute \"$REPLY\""
               else echo "Нет mtr/traceroute"; pause; fi ;;
            8) ask "URL: "; run "curl -sSI \"$REPLY\" | head -25" ;;
            9) ask "URL: "; run "wget -c \"$REPLY\" 2>&1 || curl -LO \"$REPLY\"" ;;
            10) ask "URL: "; run "curl -o /dev/null -w 'Скорость: %{speed_download} байт/с\n' \"$REPLY\"" ;;
            11) ask "Хост или сеть: "; H="$REPLY"
                if need nmap; then
                    ask "Порты [Enter = топ-100]: "; P="${REPLY:---top-ports 100}"
                    run "nmap -Pn \"$P\" \"$H\" | head -40"
                fi ;;
            12) ask "Интерфейс [any]: "; IF="${REPLY:-any}"
                ask "Фильтр (пусто = всё): "; FLT="$REPLY"
                echo "Для выхода Ctrl+C"
                if [ -n "$FLT" ]; then run "$SUDO tcpdump -i \"$IF\" -c 50 -nn \"$FLT\""; else run "$SUDO tcpdump -i \"$IF\" -c 50 -nn"; fi ;;
            13) if command -v resolvectl >/dev/null 2>&1; then run "resolvectl status | head -30"
                else run "cat /etc/resolv.conf"; fi ;;
            14) run "ip neigh show" ;;
            15) ask "Порт и протокол (например 8080/tcp): "; PRT="$REPLY"
                if command -v ufw >/dev/null 2>&1; then run "$SUDO ufw allow \"$PRT\""
                elif command -v firewall-cmd >/dev/null 2>&1; then
                    PORT="${PRT%%/*}"; PROTO="${PRT##*/}"
                    run "$SUDO firewall-cmd --permanent --add-port=${PORT}/${PROTO} && $SUDO firewall-cmd --reload"
                else echo "ufw/firewalld не найдены"; pause; fi ;;
            16) if command -v ufw >/dev/null 2>&1; then run "$SUDO ufw status verbose"
                elif command -v firewall-cmd >/dev/null 2>&1; then run "$SUDO firewall-cmd --list-all"
                else run "$SUDO nft list ruleset 2>/dev/null | head -40 || $SUDO iptables -L -n | head -40"; fi ;;
            17) echo "Открою /etc/hosts в редакторе"
                run "$SUDO \${EDITOR:-nano} /etc/hosts" ;;
            18) run "$SUDO systemctl restart NetworkManager 2>/dev/null || $SUDO systemctl restart networking 2>/dev/null || $SUDO systemctl restart systemd-networkd 2>/dev/null; echo 'Готово'" ;;
            19) run "ip -s link" ;;
            0) return ;;
        esac
    done
}

# ================= 9. ПРОЦЕССЫ И РЕСУРСЫ =================

menu_processes() {
    while true; do
        cat <<'EOF'

=== ПРОЦЕССЫ И РЕСУРСЫ ===
 1) Топ по CPU
 2) Топ по памяти
 3) Живой мониторинг (top/htop)
 4) Дерево процессов (pstree)
 5) Послать сигнал процессу (kill)
 6) Убить по имени (pkill)
 7) Сменить приоритет (renice)
 8) Кто открыл порт/файл (lsof)
 9) Дочерние процессы PID
10) CPU, память, аптайм
11) Свободная память (free)
12) I/O-нагрузка (iostat)
13) Список открытых файлов процесса
14) Среда процесса (/proc/PID/environ)
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1)  run "ps aux --sort=-%cpu | head -16" ;;
            2)  run "ps aux --sort=-%mem | head -16" ;;
            3)  if command -v htop >/dev/null 2>&1; then run "htop"; else run "top"; fi ;;
            4)  if need pstree; then run "pstree -p | head -60"; fi ;;
            5)  ask "PID: "; PID="$REPLY"
                echo "Сигналы: 15=TERM (мягко), 9=KILL (жёстко), 1=HUP, 2=INT"
                ask "Сигнал [15]: "; SIG="${REPLY:-15}"
                run "kill -\"$SIG\" \"$PID\" 2>/dev/null || $SUDO kill -\"$SIG\" \"$PID\"" ;;
            6)  ask "Имя процесса: "; NM="$REPLY"
                if confirm "Отправить SIGTERM всем \"$NM\"?"; then
                    run "pkill \"$NM\" || $SUDO pkill -9 \"$NM\""
                fi ;;
            7)  ask "PID: "; PID="$REPLY"; ask "Новый nice (-20..19): "
                run "renice -n \"$REPLY\" -p \"$PID\" 2>/dev/null || $SUDO renice -n \"$REPLY\" -p \"$PID\"" ;;
            8)  ask "Порт (например :80) или путь к файлу: "; X="$REPLY"
                if need lsof; then
                    if echo "$X" | grep -q ':[0-9]'; then run "$SUDO lsof -nP -i \"$X\""; else run "$SUDO lsof \"$X\""; fi
                fi ;;
            9)  ask "PID: "; run "ps -o pid,ppid,cmd --ppid \"$REPLY\"" ;;
            10) run "lscpu | head -12 && echo --- && free -h && echo --- && uptime" ;;
            11) run "free -h && echo --- && swapon --show" ;;
            12) if need iostat; then run "iostat -x 2 3"; fi ;;
            13) ask "PID: "; run "$SUDO ls -l /proc/$REPLY/fd 2>/dev/null | head -30" ;;
            14) ask "PID: "; run "$SUDO tr '\0' '\n' < /proc/$REPLY/environ | head -30" ;;
            0) return ;;
        esac
    done
}

# ================= 10. ЯДРО И ОБОРУДОВАНИЕ =================

menu_kernel() {
    while true; do
        cat <<'EOF'

=== ЯДРО И ОБОРУДОВАНИЕ ===
 1) Версия ядра и ОС
 2) Параметры ядра (sysctl): просмотр
 3) sysctl: изменить параметр
 4) Загруженные модули (lsmod)
 5) Загрузить/выгрузить модуль
 6) PCI-устройства (lspci)
 7) USB-устройства (lsusb)
 8) Железо (dmidecode)
 9) Датчики температуры (sensors)
10) Сообщения ядра (dmesg)
11) Обновить загрузчик (grub)
12) Время загрузки системы (systemd-analyze)
13) Информация о памяти RAM
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1) run "uname -a && echo --- && head -5 /etc/os-release" ;;
            2) ask "Ключ или Enter (все): "
               if [ -n "$REPLY" ]; then run "sysctl \"$REPLY\""; else run "sysctl -a 2>/dev/null | head -60"; fi ;;
            3) ask "Ключ (например net.ipv4.ip_forward): "; K="$REPLY"
               ask "Значение: "; V="$REPLY"
               run "$SUDO sysctl -w \"$K=$V\" && echo 'Изменение временное; для постоянного добавьте $K=$V в /etc/sysctl.d/'" ;;
            4) run "lsmod | head -40" ;;
            5) ask "Имя модуля: "; M="$REPLY"
               ask "[з]агрузить или [в]ыгрузить: "
               case "$REPLY" in
                   [Вв]*) run "$SUDO modprobe -r \"$M\"" ;;
                   *)     run "$SUDO modprobe \"$M\"" ;;
               esac ;;
            6) if need lspci; then run "lspci -k 2>/dev/null | head -40"; fi ;;
            7) if need lsusb; then run "lsusb"; fi ;;
            8) if need dmidecode; then run "$SUDO dmidecode -t system 2>/dev/null | head -30; echo ---; $SUDO dmidecode -t memory 2>/dev/null | head -30"; fi ;;
            9) if command -v sensors >/dev/null 2>&1; then run "sensors"; else echo "Пакет lm-sensors не установлен"; pause; fi ;;
            10) run "$SUDO dmesg --level=warn,err 2>/dev/null | tail -40 || $SUDO dmesg | tail -40" ;;
            11) if [ -d /boot/grub2 ]; then run "$SUDO grub2-mkconfig -o /boot/grub2/grub.cfg"
                elif [ -d /boot/grub ]; then run "$SUDO grub-mkconfig -o /boot/grub/grub.cfg"
                elif command -v update-grub >/dev/null 2>&1; then run "$SUDO update-grub"
                else echo "GRUB не найден"; pause; fi ;;
            12) if need systemd-analyze; then run "systemd-analyze && systemd-analyze blame | head -15"; fi ;;
            13) run "free -h; echo ---; head -15 /proc/meminfo; echo ---; $SUDO dmidecode -t memory 2>/dev/null | grep -E 'Size:|Type:' | head -20" ;;
            0) return ;;
        esac
    done
}

# ================= 11. ЛОГИ И МОНИТОРИНГ =================

menu_logs() {
    while true; do
        cat <<'EOF'

=== ЛОГИ И МОНИТОРИНГ ===
 1) Последние события (journalctl)
 2) Ошибки за сутки
 3) Критические события за неделю
 4) Слежение за журналом (-f)
 5) Последние входы и неудачные попытки
 6) Хвост syslog/messages
 7) Поиск по журналу
 8) Сообщения ядра (dmesg)
 9) Очистить журнал старше 7 дней
10) Принудительный logrotate
11) Логин-записи (last)
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1) run "journalctl -n 50 --no-pager" ;;
            2) run "journalctl -p err -S -1d --no-pager | tail -50" ;;
            3) run "journalctl -p crit -S -7d --no-pager | tail -50" ;;
            4) echo "Для выхода Ctrl+C"; run "journalctl -f --no-pager" ;;
            5) run "$SUDO lastb -n 20 2>/dev/null; echo ---; last -n 20" ;;
            6) if [ -f /var/log/syslog ]; then run "tail -50 /var/log/syslog"
               elif [ -f /var/log/messages ]; then run "tail -50 /var/log/messages"
               else run "journalctl -n 50 --no-pager"; fi ;;
            7) ask "Строка: "; run "journalctl --no-pager 2>/dev/null | grep -i \"$REPLY\" | tail -30" ;;
            8) run "$SUDO dmesg | tail -50" ;;
            9) run "$SUDO journalctl --vacuum-time=7d" ;;
            10) run "$SUDO logrotate -f /etc/logrotate.conf" ;;
            11) run "last -n 30" ;;
            0) return ;;
        esac
    done
}

# ================= 12. БЕЗОПАСНОСТЬ =================

menu_security() {
    while true; do
        cat <<'EOF'

=== БЕЗОПАСНОСТЬ ===
 1) Статус firewall
 2) Разрешить порт
 3) Запретить порт
 4) Конфигурация SSH-сервера
 5) Сгенерировать SSH-ключ
 6) Скопировать ключ на хост (ssh-copy-id)
 7) Авторизованные ключи (authorized_keys)
 8) Неудачные попытки входа (lastb)
 9) Статус SELinux / AppArmor
10) Срок действия пароля пользователя
11) Открытые порты с процессами
12) Проверить sshd_config и перечитать
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1) if command -v ufw >/dev/null 2>&1; then run "$SUDO ufw status verbose"
               elif command -v firewall-cmd >/dev/null 2>&1; then run "$SUDO firewall-cmd --list-all"
               else run "$SUDO nft list ruleset 2>/dev/null | head -40 || $SUDO iptables -L -n -v | head -40"; fi ;;
            2) ask "Порт/протокол (например 8080/tcp): "
               if command -v ufw >/dev/null 2>&1; then run "$SUDO ufw allow \"$REPLY\""
               elif command -v firewall-cmd >/dev/null 2>&1; then
                   PORT="${REPLY%%/*}"; PROTO="${REPLY##*/}"
                   run "$SUDO firewall-cmd --permanent --add-port=${PORT}/${PROTO} && $SUDO firewall-cmd --reload"
               else echo "ufw/firewalld не найдены"; pause; fi ;;
            3) ask "Порт/протокол: "
               if command -v ufw >/dev/null 2>&1; then run "$SUDO ufw delete allow \"$REPLY\""
               elif command -v firewall-cmd >/dev/null 2>&1; then
                   PORT="${REPLY%%/*}"; PROTO="${REPLY##*/}"
                   run "$SUDO firewall-cmd --permanent --remove-port=${PORT}/${PROTO} && $SUDO firewall-cmd --reload"
               else echo "ufw/firewalld не найдены"; pause; fi ;;
            4) run "grep -E '^(Port|PermitRootLogin|PasswordAuthentication|PubkeyAuthentication|AllowUsers|ListenAddress)' /etc/ssh/sshd_config 2>/dev/null || echo 'sshd_config не найден'" ;;
            5) ask "Тип [ed25519]: "; T="${REPLY:-ed25519}"
               ask "Файл [~/.ssh/id_ed25519]: "; F="${REPLY:-$HOME/.ssh/id_ed25519}"
               run "ssh-keygen -t \"$T\" -f \"$F\"" ;;
            6) ask "user@host: "; if need ssh-copy-id; then run "ssh-copy-id \"$REPLY\""; fi ;;
            7) ask "Пользователь: "
               run "cat /home/$REPLY/.ssh/authorized_keys 2>/dev/null || cat ~$REPLY/.ssh/authorized_keys 2>/dev/null || echo 'Файла нет'" ;;
            8) run "$SUDO lastb -n 20 2>/dev/null || echo 'Пусто'" ;;
            9) if command -v getenforce >/dev/null 2>&1; then run "getenforce && sestatus 2>/dev/null | head -15"
               elif command -v aa-status >/dev/null 2>&1; then run "$SUDO aa-status | head -15"
               else echo "SELinux и AppArmor не обнаружены"; pause; fi ;;
            10) ask "Пользователь: "; run "$SUDO chage -l \"$REPLY\"" ;;
            11) run "$SUDO ss -tulpn" ;;
            12) run "$SUDO sshd -t && echo 'Конфигурация корректна' && ($SUDO systemctl reload sshd 2>/dev/null || $SUDO systemctl reload ssh 2>/dev/null; echo 'Перечитано')" ;;
            0) return ;;
        esac
    done
}

# ================= 13. ОБСЛУЖИВАНИЕ И БЭКАПЫ =================

menu_maintenance() {
    while true; do
        cat <<'EOF'

=== ОБСЛУЖИВАНИЕ ===
 1) Обзор системы (ОС, ядро, аптайм)
 2) Синхронизация времени (NTP)
 3) Полная резервная копия каталога (tar)
 4) Зеркалирование каталога (rsync)
 5) Расписание cron текущего пользователя
 6) Добавить задачу в cron
 7) Расписание cron root
 8) Список systemd-таймеров
 9) Сменить имя хоста
10) Очистить /tmp и старые журналы
11) История перезагрузок
12) Задачи в /etc/cron.d
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1) run "uname -a && echo --- && head -5 /etc/os-release && echo --- && uptime && echo --- && df -h / | tail -1" ;;
            2) run "$SUDO systemctl enable --now systemd-timesyncd 2>/dev/null; $SUDO timedatectl set-ntp true 2>/dev/null; timedatectl status" ;;
            3) ask "Каталог для копии: "; SRC="$REPLY"
               ask "Файл архива (например /root/backup.tar.gz): "; DST="$REPLY"
               run "$SUDO tar -czf \"$DST\" -C \"\$(dirname \"$SRC\")\" \"\$(basename \"$SRC\")\" && ls -lh \"$DST\"" ;;
            4) ask "Источник: "; SRC="$REPLY"
               ask "Приёмник (можно user@host:/path): "; DST="$REPLY"
               run "rsync -avh --delete --progress \"$SRC\" \"$DST\"" ;;
            5) run "crontab -l 2>/dev/null || echo 'Задач нет'" ;;
            6) ask "Строка cron (например '0 3 * * * /usr/bin/backup.sh'): "
               run "(crontab -l 2>/dev/null; echo \"$REPLY\") | crontab - && crontab -l" ;;
            7) run "$SUDO crontab -l 2>/dev/null || echo 'Задач нет'" ;;
            8) run "systemctl list-timers --all --no-pager" ;;
            9) ask "Новое имя хоста: "; run "$SUDO hostnamectl set-hostname \"$REPLY\" && hostnamectl" ;;
            10) run "$SUDO find /tmp -type f -atime +7 -delete 2>/dev/null; $SUDO journalctl --vacuum-time=7d; echo 'Готово'" ;;
            11) run "$SUDO last reboot | head -10" ;;
            12) run "$SUDO ls -la /etc/cron.d/ 2>/dev/null; echo ---; for f in /etc/cron.d/*; do [ -f \"\$f\" ] && echo \"== \$f ==\" && head -10 \"\$f\"; done | head -40" ;;
            0) return ;;
        esac
    done
}

# ================= 14. DOCKER =================

menu_docker() {
    if ! command -v docker >/dev/null 2>&1; then
        echo "Docker не установлен."
        ask "Установить? [y/N]: "
        case "$REPLY" in
            [yY]*) case "$PM" in
                       apt) run "curl -fsSL https://get.docker.com | $SUDO bash" ;;
                       *)   run "pm_install docker" ;;
                   esac ;;
            *) return ;;
        esac
    fi
    while true; do
        cat <<'EOF'

=== DOCKER ===
 1) Список контейнеров
 2) Запустить / Остановить / Перезапустить контейнер
 3) Логи контейнера
 4) Слежение за логами (-f)
 5) Выполнить команду в контейнере (exec)
 6) Список образов
 7) Статистика (stats)
 8) Очистить неиспользуемые данные
 9) Inspect контейнера
10) Compose: статус проекта
11) Compose: up -d / down
12) Compose: логи проекта
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1) run "docker ps -a" ;;
            2) ask "Имя контейнера: "; C="$REPLY"
               ask "[s]tart / [s]top / [r]estart: "
               case "$REPLY" in
                   [Rr]*) run "docker restart \"$C\"" ;;
                   [Ss][Tt]o*) run "docker stop \"$C\"" ;;
                   *)     run "docker start \"$C\"" ;;
               esac ;;
            3) ask "Имя контейнера: "; run "docker logs --tail 50 \"$REPLY\"" ;;
            4) ask "Имя контейнера: "; echo "Для выхода Ctrl+C"; run "docker logs -f \"$REPLY\"" ;;
            5) ask "Контейнер: "; C="$REPLY"; ask "Команда [по умолчанию bash]: "; CMD="${REPLY:-bash}"
               run "docker exec -it \"$C\" \"$CMD\"" ;;
            6) run "docker images" ;;
            7) run "docker stats --no-stream" ;;
            8) if confirm "Удалить неиспользуемые образы, контейнеры, сети?"; then run "docker system prune -af"; fi ;;
            9) ask "Имя контейнера: "; run "docker inspect \"$REPLY\" | head -60" ;;
            10) ask "Каталог с docker-compose.yml [.]: "; D="${REPLY:-.}"
                run "cd \"$D\" && (docker compose ps 2>/dev/null || docker-compose ps)" ;;
            11) ask "Каталог с docker-compose.yml [.]: "; D="${REPLY:-.}"
                ask "[u]p -d или [d]own: "
                case "$REPLY" in
                    [Dd]*) run "cd \"$D\" && (docker compose down 2>/dev/null || docker-compose down)" ;;
                    *)     run "cd \"$D\" && (docker compose up -d 2>/dev/null || docker-compose up -d)" ;;
                esac ;;
            12) ask "Каталог [.]: "; D="${REPLY:-.}"
                run "cd \"$D\" && (docker compose logs --tail 50 2>/dev/null || docker-compose logs --tail 50)" ;;
            0) return ;;
        esac
    done
}

# ================= 15. ВЕБ-СЕРВЕРЫ =================

web_detect() {
    WEB=""
    if command -v nginx >/dev/null 2>&1; then WEB="nginx"
    elif command -v apache2 >/dev/null 2>&1; then WEB="apache2"
    elif command -v httpd >/dev/null 2>&1; then WEB="httpd"
    else return 1; fi
    return 0
}

web_ctl() { # web_ctl start|stop|restart|reload|status
    local action="$1"
    local svc
    case "$WEB" in
        nginx)   svc="nginx" ;;
        apache2) svc="apache2" ;;
        httpd)   svc="httpd" ;;
    esac
    if [ "$action" = "status" ]; then
        run "systemctl status \"$svc\" --no-pager -l"
    else
        run "$SUDO systemctl $action \"$svc\""
    fi
}

web_test() {
    case "$WEB" in
        nginx)         run "$SUDO nginx -t" ;;
        apache2|httpd) run "$SUDO apachectl configtest 2>/dev/null || $SUDO httpd -t" ;;
    esac
}

web_log_paths() {
    case "$WEB" in
        nginx)   echo "/var/log/nginx/" ;;
        apache2) echo "/var/log/apache2/" ;;
        httpd)   echo "/var/log/httpd/" ;;
    esac
}

web_conf_dir() {
    case "$WEB" in
        nginx)   echo "/etc/nginx" ;;
        apache2) echo "/etc/apache2" ;;
        httpd)   echo "/etc/httpd" ;;
    esac
}

menu_web() {
    if ! web_detect; then
        echo "Ни nginx, ни Apache не обнаружены."
        ask "Установить [1]nginx или [2]Apache? (пусто = нет): "
        case "$REPLY" in
            1) run "pm_install nginx" && WEB="nginx" ;;
            2) case "$PM" in
                   apt) run "pm_install apache2" && WEB="apache2" ;;
                   *)   run "pm_install httpd" && WEB="httpd" ;;
               esac ;;
            *) return ;;
        esac
    fi

    while true; do
        cat <<EOF

=== ВЕБ-СЕРВЕРЫ (обнаружен: $WEB) ===
 1) Статус службы
 2) Запустить / Остановить / Перезапустить / Reload
 3) Проверить конфигурацию
 4) Открыть конфиг в редакторе
 5) Список включённых сайтов / vhosts
 6) Включить сайт
 7) Отключить сайт
 8) Логи доступа
 9) Логи ошибок
10) Слежение за логами (-f)
11) Кто слушает 80/443
12) Создать простой сайт (vhost + каталог)
13) Проверить отдачу (curl localhost)
14) PHP: версия и включённые модули
15) Сертификаты: статус certbot
16) Сертификаты: выпустить/обновить (certbot)
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1)  web_ctl status ;;
            2)  ask "Действие [start/stop/restart/reload]: "; ACT="${REPLY:-restart}"
                web_test
                web_ctl "$ACT" ;;
            3)  web_test ;;
            4)  run "$SUDO \${EDITOR:-nano} $(web_conf_dir)" ;;
            5)  case "$WEB" in
                    nginx)
                        run "ls -l /etc/nginx/sites-enabled/ 2>/dev/null || ls -l /etc/nginx/conf.d/" ;;
                    apache2)
                        run "ls -l /etc/apache2/sites-enabled/ 2>/dev/null; echo ---; $SUDO apache2ctl -S 2>/dev/null | head -20" ;;
                    httpd)
                        run "ls -l /etc/httpd/conf.d/ 2>/dev/null; echo ---; $SUDO httpd -S 2>/dev/null | head -20" ;;
                esac ;;
            6)  ask "Имя файла сайта (без расширения): "; SITE="$REPLY"
                case "$WEB" in
                    nginx)   run "$SUDO ln -sf /etc/nginx/sites-available/$SITE /etc/nginx/sites-enabled/ && $SUDO nginx -t && $SUDO systemctl reload nginx" ;;
                    apache2) run "$SUDO a2ensite \"$SITE\" && $SUDO apache2ctl configtest && $SUDO systemctl reload apache2" ;;
                    *)       echo "Для httpd: скопируйте vhost в /etc/httpd/conf.d/"; pause ;;
                esac ;;
            7)  ask "Имя файла сайта: "; SITE="$REPLY"
                case "$WEB" in
                    nginx)   run "$SUDO rm -f /etc/nginx/sites-enabled/$SITE && $SUDO nginx -t && $SUDO systemctl reload nginx" ;;
                    apache2) run "$SUDO a2dissite \"$SITE\" && $SUDO apache2ctl configtest && $SUDO systemctl reload apache2" ;;
                    *)       echo "Для httpd: удалите файл из /etc/httpd/conf.d/"; pause ;;
                esac ;;
            8)  LOGDIR=$(web_log_paths)
                run "ls -lh $LOGDIR | head -20; echo ---; tail -30 $LOGDIR/access.log 2>/dev/null || echo 'access.log не найден — смотрите ls выше'" ;;
            9)  LOGDIR=$(web_log_paths)
                run "tail -40 $LOGDIR/error.log 2>/dev/null || echo 'error.log не найден — смотрите ls в п.8'" ;;
            10) LOGDIR=$(web_log_paths)
                echo "Для выхода Ctrl+C"
                run "tail -f $LOGDIR/access.log $LOGDIR/error.log 2>/dev/null || tail -f $LOGDIR*.log" ;;
            11) run "$SUDO ss -tlnp | grep -E ':(80|443)[[:space:]]'" ;;
            12) ask "Домен или имя сайта: "; DOMAIN="$REPLY"
                ask "Корневой каталог [/var/www/$DOMAIN]: "; ROOT="${REPLY:-/var/www/$DOMAIN}"
                run "$SUDO mkdir -p \"$ROOT\"
echo '<h1>Site OK</h1>' | $SUDO tee \"$ROOT/index.html\" >/dev/null
$SUDO chown -R www-data:www-data \"$ROOT\" 2>/dev/null || $SUDO chown -R nginx:nginx \"$ROOT\" 2>/dev/null || true"
                case "$WEB" in
                    nginx)
                        run "$SUDO tee /etc/nginx/conf.d/$DOMAIN.conf >/dev/null <<CONF
server {
    listen 80;
    server_name $DOMAIN;
    root $ROOT;
    index index.html;
}
CONF
$SUDO nginx -t && $SUDO systemctl reload nginx && echo 'Готово: http://localhost/'" ;;
                    apache2)
                        run "$SUDO tee /etc/apache2/sites-available/$DOMAIN.conf >/dev/null <<CONF
<VirtualHost *:80>
    ServerName $DOMAIN
    DocumentRoot $ROOT
</VirtualHost>
CONF
$SUDO a2ensite $DOMAIN && $SUDO apache2ctl configtest && $SUDO systemctl reload apache2 && echo 'Готово'" ;;
                    httpd)
                        run "$SUDO tee /etc/httpd/conf.d/$DOMAIN.conf >/dev/null <<CONF
<VirtualHost *:80>
    ServerName $DOMAIN
    DocumentRoot $ROOT
</VirtualHost>
CONF
$SUDO httpd -t && $SUDO systemctl reload httpd && echo 'Готово'" ;;
                esac ;;
            13) run "curl -sSI http://localhost/ 2>&1 | head -10; echo ---; curl -s http://localhost/ 2>/dev/null | head -10" ;;
            14) if command -v php >/dev/null 2>&1; then run "php -v | head -2 && php -m | head -40"
                else
                    echo "PHP не установлен"
                    ask "Установить php-fpm? [y/N]: "
                    case "$REPLY" in [yY]*) run "pm_install php-fpm" ;; esac
                fi ;;
            15) if command -v certbot >/dev/null 2>&1; then run "$SUDO certbot certificates"
                else echo "certbot не установлен"; pause; fi ;;
            16) ask "Домен(ы) через пробел (например site.ru www.site.ru): "; DOM="$REPLY"
                ask "Email для Let's Encrypt: "; EMAIL="$REPLY"
                command -v certbot >/dev/null 2>&1 || run "pm_install certbot"
                case "$WEB" in
                    nginx)         run "$SUDO certbot --nginx -d $DOM --email \"$EMAIL\" --agree-tos --redirect" ;;
                    apache2|httpd) run "$SUDO certbot --apache -d $DOM --email \"$EMAIL\" --agree-tos --redirect" ;;
                esac ;;
            0) return ;;
        esac
    done
}

# ================= 16. БАЗЫ ДАННЫХ =================

db_detect() {
    DB=""
    if command -v mariadb >/dev/null 2>&1 || command -v mysql >/dev/null 2>&1; then DB="mysql"
    fi
    command -v psql >/dev/null 2>&1 && DB="${DB:+$DB }postgres"
    command -v redis-cli >/dev/null 2>&1 && DB="${DB:+$DB }redis"
    if command -v mongosh >/dev/null 2>&1 || command -v mongo >/dev/null 2>&1; then DB="${DB:+$DB }mongodb"; fi
    echo "${DB:-ничего не обнаружено}"
}

svc_name() { # имя systemd-службы СУБД
    case "$1" in
        mysql) systemctl is-active mariadb >/dev/null 2>&1 && echo mariadb || echo mysql ;;
        *)     echo "$1" ;;
    esac
}

db_valid_name() { # проверка имени БД/пользователя: без кавычек и спецсимволов
    echo "$1" | grep -qE '^[A-Za-z0-9_.-]+$'
}

menu_db() {
    echo "Обнаружены СУБД: $(db_detect)"
    while true; do
        cat <<'EOF'

=== БАЗЫ ДАННЫХ ===
 -- Общее --
 1) Статус служб СУБД
 2) Запустить/остановить/перезапустить СУБД
 -- MySQL / MariaDB --
 3) Подключение mysql (root)
 4) Список баз и пользователей
 5) Создать базу и пользователя
 6) Дамп базы (backup)
 7) Восстановление базы из дампа
 8) Все базы одним дампом
 9) Процессы и запросы (SHOW PROCESSLIST)
10) Размеры баз
 -- PostgreSQL --
11) Подключение psql (postgres)
12) Список баз и ролей
13) Создать базу и пользователя
14) Дамп базы (pg_dump)
15) Восстановление (psql)
16) Активные запросы и подключения
17) Размеры баз
 -- Redis --
18) Статус и информация (INFO)
19) Консоль redis-cli
20) Мгновенный снимок (SAVE/BGSAVE)
21) Память и ключи
 -- MongoDB --
22) Статус и список баз
23) Список коллекций базы
24) Дамп базы (mongodump)
25) Восстановление (mongorestore)
 -- Установка --
26) Установить MySQL/MariaDB
27) Установить PostgreSQL
28) Установить Redis
 0) Назад
EOF
        ask "Выбор: "
        case "$REPLY" in
            1) run "for s in mysql mariadb postgresql redis-server redis mongod; do systemctl is-enabled \$s >/dev/null 2>&1 && { echo \"== \$s ==\"; systemctl status \$s --no-pager | head -5; }; done" ;;
            2) ask "Служба (mysql/postgresql/redis/mongod): "; S="$(svc_name \"$REPLY\")"
               ask "Действие [start/stop/restart]: "; ACT="${REPLY:-restart}"
               run "$SUDO systemctl $ACT \"$S\"" ;;

            3)  ask "Пароль root MySQL (Enter, если sudo-аутентификация): "
                if [ -n "$REPLY" ]; then run "mysql -uroot -p\"$REPLY\" -e 'SELECT VERSION();'"; else run "$SUDO mysql -e 'SELECT VERSION();'"; fi ;;
            4)  run "$SUDO mysql -e 'SHOW DATABASES;' && echo --- && $SUDO mysql -e 'SELECT User,Host FROM mysql.user;'" ;;
            5)  ask "Имя базы: "; DBN="$REPLY"
                ask "Имя пользователя: "; USR="$REPLY"
                ask "Пароль (без кавычек): "; PWD="$REPLY"
                ask "Хост пользователя [% — откуда угодно]: "; HST="${REPLY:-%}"
                if db_valid_name "$DBN" && db_valid_name "$USR"; then
                    run "$SUDO mysql <<SQL
CREATE DATABASE IF NOT EXISTS $DBN CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '$USR'@'$HST' IDENTIFIED BY '$PWD';
GRANT ALL PRIVILEGES ON $DBN.* TO '$USR'@'$HST';
FLUSH PRIVILEGES;
SQL
echo 'База и пользователь созданы'"
                else
                    echo "Имя базы/пользователя содержит недопустимые символы"; pause
                fi ;;
            6)  ask "Имя базы: "; DBN="$REPLY"
                ask "Файл дампа: "; F="$REPLY"
                run "mysqldump --single-transaction \"$DBN\" > \"$F\" && ls -lh \"$F\"" ;;
            7)  ask "Файл дампа: "; F="$REPLY"
                ask "Имя базы: "; DBN="$REPLY"
                if confirm "Данные базы $DBN будут перезаписаны. Продолжить?"; then run "$SUDO mysql \"$DBN\" < \"$F\" && echo 'Восстановлено'"; fi ;;
            8)  ask "Файл дампа: "; F="$REPLY"
                run "mysqldump --all-databases --single-transaction > \"$F\" && ls -lh \"$F\"" ;;
            9)  run "$SUDO mysql -e 'SHOW FULL PROCESSLIST;'" ;;
            10) run "$SUDO mysql -e \"SELECT table_schema AS db, ROUND(SUM(data_length+index_length)/1024/1024,1) AS MB FROM information_schema.tables GROUP BY table_schema ORDER BY MB DESC;\"" ;;

            11) run "$SUDO -u postgres psql -c 'SELECT version();'" ;;
            12) run "$SUDO -u postgres psql -c '\\l+' | head -30; echo ---; $SUDO -u postgres psql -c '\\du'" ;;
            13) ask "Имя базы: "; DBN="$REPLY"
                ask "Имя пользователя: "; USR="$REPLY"
                ask "Пароль (без кавычек): "; PWD="$REPLY"
                if db_valid_name "$DBN" && db_valid_name "$USR"; then
                    run "$SUDO -u postgres psql <<SQL
CREATE DATABASE $DBN;
CREATE USER $USR WITH PASSWORD '$PWD';
GRANT ALL PRIVILEGES ON DATABASE $DBN TO $USR;
SQL
echo 'База и пользователь созданы'"
                else
                    echo "Имя базы/пользователя содержит недопустимые символы"; pause
                fi ;;
            14) ask "Имя базы: "; DBN="$REPLY"
                ask "Файл дампа: "; F="$REPLY"
                run "$SUDO -u postgres pg_dump \"$DBN\" > \"$F\" && ls -lh \"$F\"" ;;
            15) ask "Файл дампа: "; F="$REPLY"
                ask "Имя базы: "; DBN="$REPLY"
                if confirm "Данные базы $DBN будут перезаписаны. Продолжить?"; then run "$SUDO -u postgres psql \"$DBN\" < \"$F\" && echo 'Восстановлено'"; fi ;;
            16) run "$SUDO -u postgres psql -c \"SELECT pid, usename, state, query_start, left(query,60) AS query FROM pg_stat_activity WHERE state != 'idle' ORDER BY query_start;\"" ;;
            17) run "$SUDO -u postgres psql -c \"SELECT datname AS db, pg_size_pretty(pg_database_size(datname)) AS size FROM pg_database ORDER BY pg_database_size(datname) DESC;\"" ;;

            18) run "redis-cli ping && redis-cli INFO memory | head -12 && redis-cli DBSIZE" ;;
            19) run "redis-cli" ;;
            20) ask "[s]ave (блокирует) или [b]gsave (в фоне): "
                case "$REPLY" in
                    [Bb]*) run "redis-cli BGSAVE" ;;
                    *)     run "redis-cli SAVE" ;;
                esac ;;
            21) run "redis-cli INFO keyspace; echo ---; redis-cli INFO memory | grep used_memory_human" ;;

            22) run "systemctl status mongod --no-pager | head -5; echo ---; mongosh --quiet --eval 'db.adminCommand({listDatabases:1}).databases.forEach(d=>print(d.name, d.sizeOnDisk))' 2>/dev/null || mongo --quiet --eval 'db.adminCommand({listDatabases:1}).databases.forEach(d=>print(d.name, d.sizeOnDisk))'" ;;
            23) ask "Имя базы: "; DBN="$REPLY"
                run "mongosh --quiet --eval 'db.getSiblingDB(\"$DBN\").getCollectionNames().forEach(printjson)' 2>/dev/null || mongo --quiet --eval 'db.getSiblingDB(\"$DBN\").getCollectionNames().forEach(printjson)'" ;;
            24) ask "Имя базы: "; DBN="$REPLY"
                ask "Каталог для дампа: "; D="$REPLY"
                if need mongodump; then run "mongodump --db \"$DBN\" --out \"$D\" && du -sh \"$D\""; fi ;;
            25) ask "Каталог дампа: "; D="$REPLY"
                ask "Имя базы (Enter = все из дампа): "; DBN="$REPLY"
                if need mongorestore && confirm "Восстановить в MongoDB из $D?"; then
                    if [ -n "$DBN" ]; then run "mongorestore --db \"$DBN\" \"$D/$DBN\""; else run "mongorestore \"$D\""; fi
                fi ;;

            26) case "$PM" in
                    apt)    run "pm_install mariadb-server && $SUDO systemctl enable --now mariadb && echo 'Далее выполните: $SUDO mysql_secure_installation'" ;;
                    dnf)    run "pm_install mariadb-server && $SUDO systemctl enable --now mariadb" ;;
                    zypper) run "pm_install mariadb && $SUDO systemctl enable --now mariadb" ;;
                    pacman) run "pm_install mariadb && $SUDO mariadb-install-db --user=mysql --basedir=/usr --datadir=/var/lib/mysql && $SUDO systemctl enable --now mariadb" ;;
                    apk)    run "pm_install mariadb mariadb-client && $SUDO mysql_install_db --user=mysql --datadir=/var/lib/mysql && $SUDO rc-update add mariadb && $SUDO rc-service mariadb start" ;;
                    *) echo "—"; pause ;;
                esac ;;
            27) run "pm_install postgresql postgresql-contrib && $SUDO systemctl enable --now postgresql" ;;
            28) run "pm_install redis && ($SUDO systemctl enable --now redis-server 2>/dev/null || $SUDO systemctl enable --now redis)" ;;

            0) return ;;
        esac
    done
}

# ================= ГЛАВНОЕ МЕНЮ =================

main_menu() {
    while true; do
        clear
        cat <<EOF
╔══════════════════════════════════════════════════════╗
║          СИСТЕМНОЕ АДМИНИСТРИРОВАНИЕ LINUX           ║
╠══════════════════════════════════════════════════════╣
║ Права: $WHO    Менеджер: $PM
╠══════════════════════════════════════════════════════╣
║  1) Пакеты              9) Процессы и ресурсы        ║
║  2) Службы и таймеры   10) Ядро и оборудование       ║
║  3) Пользователи       11) Логи и мониторинг         ║
║  4) Монтирование ФС    12) Безопасность              ║
║  5) Диски, LVM, RAID   13) Обслуживание/бэкапы       ║
║  6) Файлы и каталоги   14) Docker                    ║
║  7) Права доступа      15) Веб-серверы               ║
║  8) Сеть               16) Базы данных               ║
║                         0) Выход                     ║
╚══════════════════════════════════════════════════════╝
EOF
        ask "Выбор: "
        case "$REPLY" in
            1)  menu_packages ;;
            2)  menu_services ;;
            3)  menu_users ;;
            4)  menu_mount ;;
            5)  menu_disks ;;
            6)  menu_files ;;
            7)  menu_perms ;;
            8)  menu_network ;;
            9)  menu_processes ;;
            10) menu_kernel ;;
            11) menu_logs ;;
            12) menu_security ;;
            13) menu_maintenance ;;
            14) menu_docker ;;
            15) menu_web ;;
            16) menu_db ;;
            0) echo "Выход."; exit 0 ;;
            *) sleep 1 ;;
        esac
    done
}

main_menu
