# Лабораторная работа № 4. Безопасность системы и файловые системы

Студент: Калантаров Т.А.
Группа: ИС-25

## Цель работы

Настроить файрвол UFW, автоматические обновления безопасности и fail2ban. Подключить новый виртуальный диск, отформатировать его в ext4, настроить автоматическое монтирование и сделать оповещение о заполнении диска (скрипт + cron).

## Используемые средства

| Компонент | Версия |
|---|---|
| Гостевая ОС | Debian 13 «Trixie» |
| Подключение | SSH с основного компьютера (Windows): `ssh -p 2222 vboxuser@127.0.0.1` |

Команды выполнялись по SSH от имени root (`sudo -i`).

---

## Задание 1. Настройка файрвола UFW

UFW (Uncomplicated Firewall) - простая надстройка над `iptables`/`nftables`. Правила SSH добавляются **до** включения файрвола, иначе после `ufw enable` текущее SSH-подключение оборвётся.

```bash
apt update
apt install -y ufw
ufw allow ssh      # 22/tcp
ufw allow http     # 80/tcp
ufw allow https    # 443/tcp
ufw enable
```

На вопрос `Command may disrupt existing ssh connections. Proceed with operation (y|n)?` отвечаем `y` - правило для SSH уже есть, соединение не прервётся.

Проверка:

```bash
ufw status verbose
```

Файрвол активен (`Status: active`), политика по умолчанию: входящие запрещены (`deny (incoming)`), исходящие разрешены (`allow (outgoing)`). Открыты только порты 22, 80 и 443 (для IPv4 и IPv6).

![ufw status](images/01-ufw-status.png)

UFW записывает правила в цепочки netfilter. Проверка через `iptables`:

```bash
iptables -L -n
```

В цепочке `ufw-user-input` видны правила `ACCEPT` для `tcp dpt:22`, `tcp dpt:80`, `tcp dpt:443`. Для порта 443 есть и правило `udp dpt:443`: профиль `ufw allow https` открывает оба протокола (TCP для HTTPS и UDP для HTTP/3).

![iptables](images/02-iptables.png)

---

## Задание 2. Обеспечение безопасности системы

### Автоматические обновления безопасности

```bash
apt install -y unattended-upgrades
dpkg-reconfigure -plow unattended-upgrades
```

В появившемся окне выбрано **Yes**.

Проверка:

```bash
cat /etc/apt/apt.conf.d/20auto-upgrades
```

Ожидаемое содержимое:

```
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
```

`"1"` означает «раз в день»: обновляется список пакетов и устанавливаются обновления безопасности. ![Автообновления](images/03-auto-upgrades.png)

### fail2ban

fail2ban защищает от брутфорса: если с одного IP-адреса происходит много неудачных попыток входа по SSH, адрес временно блокируется файрволом.

```bash
apt install -y fail2ban python3-systemd
nano /etc/fail2ban/jail.local
```

Содержимое `/etc/fail2ban/jail.local`:

```
[DEFAULT]
ignoreip = 127.0.0.1/8 ::1 10.0.2.2
bantime  = 10m
findtime = 10m
maxretry = 5

[sshd]
enabled = true
backend = systemd
```

- `backend = systemd` - в Debian 13 логи входов хранятся в журнале systemd, а не в `/var/log/auth.log`;
- `maxretry = 5` за `findtime = 10m` - после пяти неудачных попыток IP блокируется на `bantime = 10m`;
- `ignoreip` содержит `10.0.2.2`: в режиме NAT VirtualBox все подключения с основного компьютера приходят с этого адреса, и без исключения можно заблокировать самого себя.

```bash
systemctl enable --now fail2ban
systemctl restart fail2ban
fail2ban-client status
fail2ban-client status sshd
```

Тюрьма `sshd` активна, заблокированных адресов пока нет (`Currently banned: 0`).

![fail2ban](images/04-fail2ban.png)

---

## Задание 3. Управление файловыми системами

### Создание и подключение диска

ВМ выключена (`poweroff`). В VirtualBox: **Настроить → Носители → Контроллер SATA → Добавить жёсткий диск → Создать**, тип VDI, динамический, размер 1 ГБ.

![Новый диск в VirtualBox](images/05-vbox-new-disk.png)

После запуска ВМ система видит диск как `sdb` (без разделов, 1 ГБ):

```bash
lsblk
```

![lsblk](images/06-lsblk-new-disk.png)

### Форматирование и монтирование

```bash
mkfs.ext4 /dev/sdb
mkdir -p /mnt/storage
mount /dev/sdb /mnt/storage
df -h /mnt/storage
```

Диск отформатирован в ext4 и подключён к каталогу `/mnt/storage`.

![mkfs и mount](images/07-mkfs-mount.png)

### Автоматическое монтирование

Имя `/dev/sdb` может измениться при добавлении других дисков, поэтому в `/etc/fstab` диск указывается по UUID (так рекомендуется в лекции). UUID определяется командой:

```bash
blkid /dev/sdb
```

В конец файла `/etc/fstab` добавлена строка (UUID взят из вывода `blkid`):

```
UUID=c4f5cf55-3896-4973-9629-8df79817ccbd  /mnt/storage  ext4  defaults,nofail  0  2
```

| Поле | Значение |
|---|---|
| `UUID=...` | идентификатор файловой системы |
| `/mnt/storage` | точка монтирования |
| `ext4` | тип файловой системы |
| `defaults,nofail` | стандартные параметры; `nofail` - если диска нет, загрузка системы не останавливается |
| `0` | резервное копирование `dump` не используется |
| `2` | проверка `fsck` при загрузке после корневой ФС |

Проверка записи без перезагрузки: сначала размонтировать, затем смонтировать по `fstab`:

```bash
umount /mnt/storage
systemctl daemon-reload
mount -a
findmnt /mnt/storage
```

![fstab](images/08-fstab.png)

Затем выполнена перезагрузка (`reboot`). После неё диск подключился автоматически:

```bash
lsblk -f
df -h /mnt/storage
```

![После перезагрузки](images/09-after-reboot.png)

---

## Задание 4. Мониторинг дискового пространства

### du - размер каталогов

```bash
du -sh /home/*
du -sh /var/* 2>/dev/null | sort -h | tail -5
```

`-s` - только итог по каталогу, `-h` - в понятных единицах (K, M, G). Вторая команда показывает пять самых больших каталогов в `/var`.

![du](images/10-du.png)

### df - свободное место на дисках

```bash
df -h     # место
df -i     # inode
```

`df -h` показывает размер, занято, свободно и процент заполнения каждой файловой системы. `df -i` - то же для inode: место может быть свободно, но закончиться inode.

![df](images/11-df.png)

### lsblk - диски и разделы

```bash
lsblk
lsblk -f
```

Видно, что `sdb` смонтирован в `/mnt/storage`, тип ФС `ext4`, показан UUID.

![lsblk](images/12-lsblk.png)

### fdisk - подробная информация о дисках

```bash
fdisk -l
```

Для `/dev/sdb` выведены размер (1 GiB), число секторов и размер сектора. Таблицы разделов у `sdb` нет: ext4 создана на всём диске.

![fdisk -l](images/13-fdisk-l.png)

### Оповещение при заполнении 80%

Скрипт `/root/disk_check.sh` (копия лежит в репозитории: [scripts/disk_check.sh](scripts/disk_check.sh)):

```bash
#!/bin/bash
# Оповещение о заполнении диска. Использование: disk_check.sh [порог_в_процентах]
LIMIT=${1:-80}
LOG=/var/log/disk_alert.log

for MP in / /mnt/storage; do
    USAGE=$(df --output=pcent "$MP" 2>/dev/null | tail -1 | tr -d ' %')
    [ -z "$USAGE" ] && continue

    if [ "$USAGE" -ge "$LIMIT" ]; then
        MSG="Диск $MP заполнен на $USAGE% (порог $LIMIT%)"
        echo "$(date '+%F %T') $MSG" >> "$LOG"
        wall "$MSG"
    fi
done
```

Как работает скрипт:

- порог берётся из первого аргумента, а если он не указан - равен 80;
- `df --output=pcent "$MP"` выводит только процент заполнения точки монтирования, `tr -d ' %'` убирает пробелы и знак `%`;
- проверяются два раздела: корневой `/` и новый диск `/mnt/storage`;
- если заполнение больше или равно порогу, сообщение дописывается в `/var/log/disk_alert.log` и выводится всем пользователям командой `wall`.

```bash
chmod +x /root/disk_check.sh
```

**Проверка.** Корневой раздел заполнен лишь на несколько процентов, поэтому проверка выполнена двумя способами.

1. Тест с заниженным порогом (скрипт не меняется):

```bash
/root/disk_check.sh 5
cat /var/log/disk_alert.log
```

2. Реальное заполнение нового диска до 80%+: создаётся файл 850 МБ на диске 1 ГБ, запускается скрипт с порогом по умолчанию, затем файл удаляется:

```bash
fallocate -l 850M /mnt/storage/big.bin
df -h /mnt/storage
/root/disk_check.sh
cat /var/log/disk_alert.log
rm /mnt/storage/big.bin
```

Скрипт сработал: сначала при тестовом пороге 5 для `/` (заполнен на 25%), затем для `/mnt/storage` (заполнен на 94% при пороге 80). Обе записи добавлены в `/var/log/disk_alert.log`.

![Оповещение](images/14-disk-alert.png)

Запуск скрипта добавлен в cron root, проверка выполняется каждый час:

```bash
crontab -e
```

```
0 * * * * /root/disk_check.sh
```

Поля: минута, час, день месяца, месяц, день недели. Список заданий проверен командой `crontab -l` (первая строка - перезапуск Apache из лабораторной работы № 3).

![Скрипт и cron](images/15-script-cron.png)

---

## Вывод

Настроен файрвол UFW: открыты только SSH, HTTP и HTTPS, правила проверены через `ufw status` и `iptables`. Включены автоматические обновления безопасности, установлен fail2ban для защиты SSH от подбора паролей. Добавлен виртуальный диск 1 ГБ, отформатирован в ext4, смонтирован в `/mnt/storage` и подключается автоматически при загрузке по UUID. Изучены команды `du`, `df`, `lsblk`, `fdisk`, настроено оповещение при заполнении диска на 80% (скрипт + cron).
