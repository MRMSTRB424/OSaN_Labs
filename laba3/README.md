# Лабораторная работа № 3. Управление пакетами, системными сервисами и настройка сети

Студент: Калантаров Т.А.
Группа: ИС-25

## Цель работы

Настроить репозитории и установить пакеты, научиться управлять сервисами через `systemctl` и `cron`, настроить статический IP-адрес и изучить команды диагностики сети.

## Используемые средства

| Компонент | Версия |
|---|---|
| Гостевая ОС | Debian 13 «Trixie» |
| Подключение | SSH с основного компьютера (Windows): `ssh -p 2222 vboxuser@127.0.0.1` |

Команды выполнялись по SSH от имени root (`sudo -i`) или через `sudo`.

---

## Задание 1. Управление пакетами

### Настройка sources.list

В файл `/etc/apt/sources.list` добавлены официальные репозитории Debian и зеркало Яндекса:

```
deb http://deb.debian.org/debian trixie main contrib non-free non-free-firmware
deb http://deb.debian.org/debian trixie-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security trixie-security main contrib non-free non-free-firmware

deb http://mirror.yandex.ru/debian trixie main contrib non-free non-free-firmware
```

`trixie` - кодовое имя Debian 13. Зеркало - копия официального репозитория на другом сервере, которая может быть ближе и скачиваться быстрее. `main` - свободное ПО, `contrib` и `non-free` - ПО с ограничениями, `non-free-firmware` - проприетарные прошивки.

![sources.list](images/01-sources-list.png)

```bash
sudo apt update
```

Списки пакетов загружены и с официальных серверов Debian, и с зеркала Яндекса.

![apt update](images/02-apt-update.png)

### Установка пакетов

```bash
sudo apt install -y vim curl net-tools apache2
```

![Установка пакетов](images/03-apt-install.png)

### Скрипт установки пакетов

Создан файл `install_packages.sh` в каталоге `~/bash_script` (копия скрипта лежит в репозитории: [scripts/install_packages.sh](scripts/install_packages.sh)):

```bash
#!/bin/bash

PACKAGES="vim curl net-tools apache2"

if [ "$EUID" -ne 0 ]; then
    echo "Запустите через root"
    exit 1
fi

apt-get update
for pkg in $PACKAGES; do
    if dpkg -s "$pkg" &>/dev/null; then
        echo "$pkg уже установлен"
    else
        apt-get install -y "$pkg" && echo "$pkg установлен" || echo "ОШИБКА: $pkg"
    fi
done
```

Скрипт проверяет, что запущен от root (`$EUID`), обновляет списки пакетов и по очереди проверяет каждый пакет командой `dpkg -s`: если пакета нет - устанавливает его, иначе пропускает. Первая строка `#!/bin/bash` обязательна: без неё `sudo` запускает файл через `dash`, где не работают `$EUID` и `&>`.

```bash
chmod +x install_packages.sh
sudo ./install_packages.sh
```

Все пакеты уже были установлены на предыдущем шаге, поэтому скрипт сообщает «уже установлен» для каждого из них.

![Скрипт установки](images/04-install-script.png)

### Проверка Apache

В режиме NAT добавлено правило проброса порта: **Сеть → Адаптер 1 → Дополнительно → Проброс портов** - TCP, адрес хоста `127.0.0.1`, порт хоста `8080`, порт гостя `80`. Страница Apache открывается в браузере на Windows по адресу `http://127.0.0.1:8080`:

![Страница Apache](images/05-apache-browser.png)

---

## Задание 2. Работа с системными сервисами

```bash
sudo systemctl enable apache2 ssh       # включить автозапуск
sudo systemctl is-enabled apache2 ssh   # проверить автозапуск
sudo systemctl stop apache2             # остановить
sudo systemctl status apache2           # статус (inactive)
```

Автозапуск включён для обеих служб (`enabled`). После `stop` Apache имеет статус `inactive (dead)`.

![systemctl, часть 1](images/06-systemctl-1.png)

```bash
sudo systemctl start apache2            # запустить
sudo systemctl status apache2           # статус (active)
```

После `start` статус службы `active (running)`.

![systemctl, часть 2](images/07-systemctl-2.png)

Остальные команды:

```bash
sudo systemctl disable apache2          # выключить автозапуск
sudo systemctl enable --now apache2     # включить автозапуск и сразу запустить
```

| Команда | Что делает |
|---|---|
| `systemctl enable` | включает автозапуск службы при загрузке системы |
| `systemctl disable` | отключает автозапуск |
| `systemctl start` / `stop` | запускает / останавливает службу сейчас |
| `systemctl restart` | перезапускает службу |
| `systemctl status` | показывает состояние службы и последние строки журнала |
| `systemctl is-enabled` | показывает, включён ли автозапуск |

### Перезапуск Apache через cron

```bash
crontab -e
```

В открывшемся редакторе (`nano`) добавлена строка - перезапуск Apache каждый день в 4:00:

```
0 4 * * * /usr/bin/systemctl restart apache2
```

Поля: минута, час, день месяца, месяц, день недели (`*` - любое значение). Список заданий проверен командой `crontab -l`. Задание добавлено в crontab пользователя root, так как для перезапуска службы нужны права администратора.

![cron](images/08-cron.png)

---

## Задание 3. Конфигурация сети

### До настройки

Файл `/etc/network/interfaces` содержит только интерфейс `lo` (loopback). Адрес основного интерфейса `enp0s3` выдан автоматически по DHCP: в выводе `ip a` у адреса `10.0.2.15/24` указано `dynamic`, а маршрут по умолчанию имеет `proto dhcp`.

```bash
cat /etc/network/interfaces
ip a
ip route
```

![Сеть до настройки](images/09-network-before.png)

### Статический IP

В файл `/etc/network/interfaces` добавлена статическая настройка интерфейса `enp0s3` (сеть VirtualBox NAT: адрес ВМ `10.0.2.15`, шлюз `10.0.2.2`, DNS-сервер VirtualBox `10.0.2.3`). В файле сохранены `source /etc/network/interfaces.d/*` и интерфейс `lo`:

```
auto enp0s3
iface enp0s3 inet static
    address 10.0.2.15/24
    gateway 10.0.2.2
    dns-nameservers 10.0.2.3
```

| Параметр | Значение |
|---|---|
| `auto` | поднимать интерфейс при загрузке |
| `iface ... inet static` | интерфейс IPv4 со статической настройкой |
| `address` | IP-адрес и маска (`/24` = 255.255.255.0) |
| `gateway` | шлюз по умолчанию |
| `dns-nameservers` | адрес DNS-сервера |

NetworkManager отключён для интерфейса `enp0s3`, настройки применены командой `ifup enp0s3`. В выводе `ip a` у адреса `10.0.2.15/24` больше нет слова `dynamic` (срок аренды `valid_lft forever`), а маршрут по умолчанию `default via 10.0.2.2` не имеет пометки `proto dhcp` - адрес задан статически.

![interfaces](images/10-interfaces.png)

### Проверка

```bash
ip a show enp0s3
ifconfig enp0s3
ip route
ping -c 4 8.8.8.8
getent hosts debian.org
curl -sI http://deb.debian.org | head -1
```

`ip` и `ifconfig` (из пакета `net-tools`) показывают один и тот же адрес `10.0.2.15`, маршрут по умолчанию идёт через шлюз `10.0.2.2`. `ping` показывает 0% потерь, то есть внешняя сеть доступна. `getent hosts` проверяет работу DNS (имя `debian.org` разрешилось), `curl` - доступ по HTTP (ответ `200 OK`).

![Проверка сети](images/11-network-check.png)

---

## Задание 4. Диагностика сетевых проблем

| Команда | Что делает | Пример |
|---|---|---|
| `traceroute` | показывает путь пакета до сервера по узлам | `traceroute 8.8.8.8` |
| `netstat` | показывает открытые порты, соединения и маршруты (устаревшая команда) | `netstat -tulpn` |
| `ss` | то же, что `netstat`, но новее и быстрее | `ss -tulpn` |

Ключи `-tulpn`: `t` - TCP, `u` - UDP, `l` - только слушающие порты, `p` - показать процесс, `n` - числа вместо имён.

### traceroute

```bash
apt install -y traceroute
traceroute -n 8.8.8.8
traceroute -T -p 443 ya.ru
```

Первый узел - шлюз VirtualBox `10.0.2.2`, дальше строки `* * *`: VirtualBox NAT не пропускает ответы промежуточных узлов, поэтому путь не виден. Ключ `-n` отключает преобразование адресов в имена. Трассировка по TCP на порт 443 (`-T -p 443`) доходит до сайта `ya.ru` за один шаг, так как NAT сам устанавливает соединение.

![traceroute](images/12-traceroute.png)

### netstat

```bash
netstat -tulpn   # открытые порты
netstat -rn      # таблица маршрутов
```

Порт 22 слушает `sshd` (SSH), порт 80 - `apache2`, порт 631 - `cupsd` (печать), порты 5353 - `avahi-daemon`. Маршрут по умолчанию идёт через шлюз `10.0.2.2` (интерфейс `enp0s3`).

![netstat](images/13-netstat.png)

### ss

```bash
ss -tulpn                  # открытые порты
ss -tn state established   # активные соединения
ss -s                      # общая статистика
```

Видны те же порты 22 и 80, а также текущее SSH-подключение с основного компьютера (`10.0.2.15:22` ← `10.0.2.2`). `ss -s` показывает общее число сокетов по протоколам.

![ss](images/14-ss.png)

---

## Вывод

Настроены репозитории, установлены пакеты `vim`, `curl`, `net-tools`, `apache2`, в том числе bash-скриптом. Настроен автозапуск Apache и SSH, изучены команды `systemctl` и настроен ежедневный перезапуск Apache через cron. Настроен статический IP-адрес в `/etc/network/interfaces` и проверена сеть командами `ip`, `ifconfig`, `ping`. Изучены команды диагностики `traceroute`, `netstat` и `ss`.
