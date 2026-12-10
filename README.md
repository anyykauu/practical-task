# Развёртывание Outline и инфраструктуры

**Версия документации и конфигурации: 1.0.1**

Это руководство описывает установку системы на локальную виртуальную машину в VMware Workstation на компьютере с Windows. Внутри VM устанавливается Ubuntu Server 24.04 LTS, а Ansible запускается из Ubuntu в WSL2. В состав входят Outline, PostgreSQL, Redis, Authentik, HAProxy, PGAdmin, Prometheus, Grafana и экспортеры метрик. Docker Compose запускает сервисы, Ansible подготавливает сервер и размещает конфигурацию.

Руководство предназначено для пользователя, который развёртывает проект на своём компьютере. Значения в угловых скобках, например <IP_VM>, замените своими. Не копируйте угловые скобки в команды.

> Это локальная учебная конфигурация. HTTPS использует сертификат, созданный собственным центром сертификации проекта. Чтобы Edge на компьютере-хосте доверял сайту, установите выданный проектом CA-сертификат в хранилище текущего пользователя Windows.

## Содержание

- [Состав системы](#состав-системы)
- [Создание локальной VM](#1-создайте-локальную-виртуальную-машину-в-vmware)
- [Требования](#2-проверьте-требования)
- [Подготовка Ubuntu Server](#3-подготовьте-ubuntu-server)
- [Подготовка управляющего компьютера](#4-подготовьте-управляющий-компьютер)
- [Подключение по SSH и Ansible](#5-настройте-ssh-и-проверьте-ansible)
- [Получение проекта](#6-получите-проект-и-настройте-inventory)
- [Локальная сеть и имена](#7-настройте-локальную-сеть-и-имена)
- [Развёртывание](#8-разверните-систему)
- [Настройка входа через Authentik](#9-настройте-вход-outline-через-authentik)
- [Доверие HTTPS-сертификату в Windows](#доверие-https-сертификату-в-windows)
- [Проверка сервисов](#10-проверьте-систему)
- [Резервное копирование и восстановление](#11-резервное-копирование-и-восстановление)
- [Обновление и остановка](#12-обслуживание-системы)
- [Устранение неполадок](#13-устранение-неполадок)
- [Защита данных](#защита-секретов-и-данных)
- [Официальные ссылки](#официальные-ссылки)

## Состав системы

| Компонент | Назначение | Адрес после настройки |
|---|---|---|
| Outline | База знаний и документы | https://docs.practical.test |
| Authentik | Единый вход по OIDC | https://auth.practical.test |
| PostgreSQL | База Outline и отдельная база Authentik | Только внутренняя сеть Docker |
| Redis | Кэш и служебные данные Outline | Только внутренняя сеть Docker |
| HAProxy | Входной HTTP/HTTPS-прокси и маршрутизация | Порты 80 и 443 |
| PGAdmin | Веб-интерфейс управления PostgreSQL | https://docs.practical.test/pgadmin/ |
| Prometheus | Сбор метрик и проверок доступности | https://docs.practical.test/prometheus/ |
| Grafana | Дашборды мониторинга | https://docs.practical.test/grafana/ |

Внешние порты баз данных и мониторинга не публикуются. Входящий веб-трафик проходит через HAProxy. HTTP перенаправляется на HTTPS.

## 1. Создайте локальную виртуальную машину в VMware

Нужны VMware Workstation и официальный ISO Ubuntu Server 24.04 LTS:

- [Загрузить Ubuntu Server 24.04 LTS](https://releases.ubuntu.com/24.04/)
- [Инструкция по установке Ubuntu Server](https://ubuntu.com/tutorials/install-ubuntu-server)
- [Загрузка VMware Workstation](https://knowledge.broadcom.com/external/article/368667/download-and-license-vmware-desktop-hypervisor.html)

Для обычного компьютера с процессором Intel или AMD скачайте файл Server install image для AMD64. Не выбирайте Desktop-образ или ARM64-образ.

В мастере VMware:

1. Создайте новую виртуальную машину. Для стандартного учебного запуска выберите Typical.
2. Укажите скачанный ISO Ubuntu Server 24.04 LTS.
3. Назовите VM, например Ubuntu Server 24.04 LTS, и выберите папку на компьютере с достаточным свободным местом.
4. Выделите 2 CPU и не менее 4 ГБ RAM. Если на компьютере достаточно памяти, выделите 6 ГБ. Закройте тяжёлые программы Windows, если VM начинает работать медленно.
5. Создайте виртуальный диск не менее 40 ГБ. Разбиение диска на несколько файлов или хранение одним файлом не меняет работу проекта.
6. В параметрах сетевого адаптера VM выберите NAT и проверьте, что адаптер подключён. NAT позволяет VM выходить в интернет через компьютер-хост.
7. Завершите мастер и запустите VM.

В установщике Ubuntu Server:

1. Выберите язык и раскладку клавиатуры.
2. Оставьте автоматическую настройку сети через DHCP. Для обычной домашней сети это настройка по умолчанию.
3. Оставьте поле Proxy address пустым, если ваша сеть не требует прокси.
4. Используйте предложенное зеркало пакетов Ubuntu.
5. Выберите использование всего виртуального диска. Установщик форматирует диск VM, а не физический диск Windows.
6. Создайте имя пользователя и пароль Ubuntu. Сохраните их: пароль понадобится для sudo.
7. На экране SSH включите **Install OpenSSH server**.
8. Не устанавливайте дополнительные snaps, если они не нужны.
9. Подтвердите установку, дождитесь её завершения и перезагрузите VM. Если установщик попросит извлечь ISO, отключите его в VMware.

После входа в Ubuntu проверьте IP и SSH:

```bash
hostname -I
sudo systemctl status ssh --no-pager
```

Запишите IP VM. В следующих разделах вместо <IP_VM> указывайте этот адрес. Он может измениться после перезапуска VMware.

## 2. Проверьте требования

Для локальной учебной VM необходимы:

- компьютер с Windows 10/11, поддерживающий аппаратную виртуализацию;
- VMware Workstation;
- не менее 2 виртуальных CPU для VM;
- 4 ГБ RAM для базового запуска всего стека; 6 ГБ предпочтительнее, если это позволяет память компьютера;
- виртуальный диск не менее 40 ГБ;
- интернет на компьютере-хосте и в Ubuntu VM для установки пакетов и загрузки Docker-образов;
- доступ к VM по SSH из Ubuntu WSL;
- свободные порты 80 и 443 внутри Ubuntu VM и возможность подключиться к ним с Windows-компьютера.

Система предназначена для проверки с компьютера-хоста. Она не публикуется в интернете, а доменные имена будут настроены только на Windows-компьютере.

## 3. Подготовьте Ubuntu Server

При установке создайте обычного пользователя с правом sudo и включите **Install OpenSSH server**. Не используйте постоянную работу под root.

После установки войдите в консоль VM и проверьте версию и сеть:

```bash
lsb_release -a
hostname -I
sudo systemctl status ssh --no-pager
```

Обновите пакеты:

```bash
sudo apt update
sudo apt upgrade -y
```

Узнайте IP ещё раз командой hostname -I. Он понадобится для SSH и Ansible. Если IP изменился, используйте новое значение.

## 4. Подготовьте управляющий компьютер: WSL2 и Ansible

Ansible запускается в Ubuntu WSL на компьютере Windows и подключается к Ubuntu Server в VMware по SSH.

Откройте PowerShell от имени обычного пользователя и установите WSL с Ubuntu:

```powershell
wsl --install -d Ubuntu
```

Перезапустите Windows, если система попросит об этом. Откройте приложение Ubuntu из меню «Пуск» и создайте отдельное имя пользователя и пароль для WSL. Это учётная запись WSL; она не заменяет пользователя Ubuntu Server внутри VMware.

В терминале Ubuntu WSL установите Ansible, SSH-клиент и Git:

```bash
sudo apt update
sudo apt install -y ansible-core openssh-client git
```

Установка WSL по умолчанию использует системное расположение Windows. Специальный путь или диск для WSL не требуется.

## 5. Настройте SSH и проверьте Ansible

Откройте Ubuntu WSL на компьютере-хосте. Создайте SSH-ключ:

```bash
ssh-keygen -t ed25519 -C "practical-task-ansible"
```

Нажмите Enter, чтобы принять путь по умолчанию. При желании задайте парольную фразу для ключа. Приватный файл ~/.ssh/id_ed25519 не передавайте другим и не добавляйте в Git.

Установите открытый ключ на Ubuntu Server в VMware:

```bash
ssh-copy-id <ПОЛЬЗОВАТЕЛЬ_VM>@<IP_VM>
```

При первом подключении проверьте fingerprint VM и введите yes для подтверждения. Затем введите пароль пользователя Ubuntu Server. Проверьте подключение по ключу:

```bash
ssh <ПОЛЬЗОВАТЕЛЬ_VM>@<IP_VM>
exit
```

Если команда ssh входит в VM и после exit возвращает в WSL без запроса пароля Ubuntu, подключение по ключу работает.

Проверьте доступность VM через Ansible:

```bash
ansible all -i '<IP_VM>,' -u <ПОЛЬЗОВАТЕЛЬ_VM> --private-key ~/.ssh/id_ed25519 -m ping
```

Успешный результат содержит SUCCESS и "ping": "pong". Если команда не подключается, проверьте, что VM включена, адрес IP актуален, SSH запущен, а сетевой адаптер VMware установлен в NAT.

## 6. Получите проект и настройте inventory

В Ubuntu WSL клонируйте репозиторий проекта:

```bash
git clone https://github.com/anyykauu/practical-task.git
cd practical-task
cp ansible/inventory/hosts.ini.example ansible/inventory/hosts.ini
```

Откройте ansible/inventory/hosts.ini и укажите IP VM и имя пользователя, созданного при установке Ubuntu Server:

```ini
[outline]
server ansible_host=<IP_VM> ansible_user=<ПОЛЬЗОВАТЕЛЬ_VM> ansible_ssh_private_key_file=~/.ssh/id_ed25519

[outline:vars]
ansible_python_interpreter=/usr/bin/python3
```

hosts.ini содержит локальные настройки и исключён из Git. Не добавляйте его в репозиторий.

Проверьте синтаксис playbook из каталога practical-task:

```bash
ansible-playbook --syntax-check -i ansible/inventory/hosts.ini ansible/deploy.yml
```

Эта команда проверяет playbook, но не устанавливает систему.

При запуске playbook проект загружается с GitHub из ветки main. Если вы меняли исходники, сначала опубликуйте эти изменения в main. Иначе VM получит версию, уже размещённую в репозитории.

## 7. Настройте локальную сеть и имена

Для учебного экземпляра используйте зарезервированный домен practical.test. Он не требует покупки домена и будет разрешаться только на компьютере-хосте.

В консоли Ubuntu VM узнайте текущий адрес:

```bash
hostname -I
```

На Windows запустите Блокнот от имени администратора и откройте файл:

```text
%SystemRoot%\System32\drivers\etc\hosts
```

Добавьте в конец файла одну строку, заменив <IP_VM> на адрес виртуальной машины:

```text
<IP_VM> docs.practical.test auth.practical.test
```

Сохраните файл. Эта настройка нужна только на компьютере-хосте, где открыт браузер. Если IP VM изменится, обновите строку.

В PowerShell проверьте, что Windows видит VM по SSH:

```powershell
Test-NetConnection <IP_VM> -Port 22
```

Если TcpTestSucceeded имеет значение False, проверьте, что VM включена, сетевой адаптер VMware установлен в NAT, а SSH-сервер Ubuntu работает.

## 8. Разверните систему

Из каталога проекта на управляющем компьютере запустите playbook:

```bash
ansible-playbook -i ansible/inventory/hosts.ini ansible/deploy.yml --ask-become-pass
```

Ansible запросит:

- пароль sudo пользователя Ubuntu;
- базовый домен, например practical.test;
- пароль основной базы PostgreSQL;
- email и пароль администратора PGAdmin;
- пароль администратора Grafana.

Для пароля PostgreSQL используйте только латинские буквы и цифры: он включается в строку подключения базы. Пароли вводятся в локальном запросе Ansible и не отображаются. Не публикуйте их и не сохраняйте в Git.

Playbook устанавливает Docker и Compose, Git и OpenSSL, настраивает UFW, клонирует проект в /opt/practical-task, генерирует секреты и сертификаты при первом запуске, создаёт закрытый .env и запускает сервисы. Открытый CA-сертификат Ansible сохраняет в каталоге outputs в рабочей копии проекта внутри Ubuntu WSL.

Первый запуск может занять несколько минут: Docker загружает образы.

## 9. Настройте вход Outline через Authentik

После запуска стека настройте вход по OpenID Connect. Сначала выполните раздел «Доверие HTTPS-сертификату в Windows», затем откройте Authentik по адресу https://auth.practical.test. При первом запуске завершите первоначальную настройку и войдите в административный интерфейс.

Создайте Provider и приложение для Outline:

1. Откройте раздел Applications и создайте OAuth2/OpenID Provider.
2. Выберите confidential client и authorization code flow.
3. Укажите redirect URI:

```text
https://docs.practical.test/auth/oidc.callback
```

4. Включите scopes openid, profile и email.
5. Создайте приложение Outline со slug outline и свяжите его с Provider. Slug должен соответствовать issuer URL.
6. Сохраните Client ID и Client Secret Provider. Это секретные значения; не публикуйте их и не отправляйте другим.

Подключитесь к VM из Ubuntu WSL по SSH, заменив значения на свои:

```bash
ssh <ПОЛЬЗОВАТЕЛЬ_VM>@<IP_VM>
```

Откройте закрытый файл настроек:

```bash
sudo nano /opt/practical-task/.env
```

Добавьте в конец файла выданные значения OIDC_CLIENT_ID и OIDC_CLIENT_SECRET. Не меняйте SECRET_KEY, UTILS_SECRET и пароли баз данных. В nano сохраните файл сочетанием Ctrl+O, подтвердите Enter и выйдите сочетанием Ctrl+X. Затем перезапустите Outline:

```bash
cd /opt/practical-task
sudo docker compose up -d --force-recreate outline
```

Откройте https://docs.practical.test, выберите вход через Authentik и создайте тестовый документ. Обновите страницу, чтобы убедиться, что документ сохранился.

Подробные официальные инструкции: [интеграция Authentik и Outline](https://docs.goauthentik.io/integrations/services/outline/) и [настройка OIDC в Outline](https://docs.getoutline.com/s/hosting/doc/oidc-8CPBm6uC0I).

## Доверие HTTPS-сертификату в Windows

Для локального HTTPS Ansible создаёт собственный CA и серверный сертификат. Edge не доверяет этому CA автоматически.

После развёртывания Ansible сохраняет открытый CA-сертификат в папке outputs рабочей копии проекта внутри Ubuntu WSL. Откройте эту папку в Проводнике Windows из Ubuntu WSL:

```bash
explorer.exe "$(wslpath -w outputs)"
```

Скопируйте файл ca-practical.test.crt в папку Downloads Windows. Устанавливайте только этот открытый сертификат. Приватный ключ certs/ca.key остаётся на VM и не должен передаваться.

Откройте PowerShell от имени текущего пользователя и выполните:

```powershell
certutil -user -addstore -f Root "$env:USERPROFILE\Downloads\ca-practical.test.crt"
```

Закройте и заново откройте Edge. Затем откройте https://docs.practical.test. Если сертификат не доверен, проверьте, что установлен именно CA-файл проекта в хранилище текущего пользователя Windows.

## 10. Проверьте систему

На Ubuntu Server в VMware проверьте состояние контейнеров:

```bash
cd /opt/practical-task
sudo docker compose ps
```

После запуска контейнеры должны иметь статус Up; у сервисов с healthcheck ожидается healthy. Если видите Restarting, Exited или unhealthy, посмотрите журналы:

```bash
sudo docker compose logs --tail 100 outline
sudo docker compose logs --tail 100 authentik-server
sudo docker compose logs --tail 100 haproxy
sudo docker compose logs --tail 100 prometheus
sudo docker compose logs --tail 100 grafana
```

В PowerShell на компьютере-хосте проверьте соединение и HTTPS-ответ:

```powershell
Test-NetConnection docs.practical.test -Port 443
curl.exe --cacert "$env:USERPROFILE\Downloads\ca-practical.test.crt" -I https://docs.practical.test
```

Для проверки порта ожидается TcpTestSucceeded: True. В Edge откройте:

- https://docs.practical.test — Outline;
- https://docs.practical.test/pgadmin/ — PGAdmin;
- https://docs.practical.test/grafana/ — Grafana;
- https://docs.practical.test/prometheus/targets — Prometheus. Доступные targets должны иметь статус UP.

В PGAdmin добавьте подключение к базе Outline: Host postgres, Port 5432, Maintenance database outline, Username outline. Пароль — тот, который был введён при запуске Ansible.

В Grafana откройте папку Infrastructure и дашборд Practical Task — services overview. Запросы up, probe_success, pg_up и haproxy_up помогают проверить состояние компонентов; значение 1 означает успешную проверку.

## 11. Резервное копирование и восстановление

Резервное копирование запускайте на сервере из каталога проекта:

```bash
cd /opt/practical-task
sudo bash scripts/backup.sh
```

Скрипт сохраняет дампы обеих баз PostgreSQL и архивы Docker volumes в backups/. Каталог с копиями не добавляется в репозиторий. После создания перенесите резервную копию в отдельное защищённое место.

Скрипт не включает серверный файл .env и каталог certs. Для полного восстановления отдельно сохраните закрытый .env и весь каталог /opt/practical-task/certs/ в защищённом месте. Не добавляйте их в репозиторий.


Восстановление перезаписывает существующие данные. Сначала проверьте его на отдельной тестовой VM. Возьмите одинаковую UTC-метку из имён файлов резервной копии и выполните:

```bash
cd /opt/practical-task
sudo bash scripts/restore.sh ./backups <UTC_МЕТКА>
```

Скрипт попросит ввести RESTORE. Продолжайте только после проверки пути и наличия отдельной копии текущих данных.

## 12. Обслуживание системы

Остановить контейнеры, сохранив Docker volumes:

```bash
cd /opt/practical-task
sudo docker compose down
```

Запустить сервисы снова:

```bash
sudo docker compose up -d
sudo docker compose ps
```

Не используйте docker compose down -v, если нужно сохранить данные: флаг -v удаляет тома.

Чтобы корректно выключить Ubuntu VM, выполните в её терминале:

```bash
sudo poweroff
```

Затем запустите VM снова через VMware Workstation. Docker и контейнеры с restart unless-stopped должны стартовать вместе с Ubuntu.

Перед обновлением создайте резервную копию. Playbook получает код из ветки main; после публикации обновлений можно повторно запустить Ansible командой из раздела развёртывания. Перед обновлением версий образов проверяйте release notes компонентов и совместимость PostgreSQL. Не заменяйте SECRET_KEY, UTILS_SECRET и CA при обычном обновлении.

## 13. Устранение неполадок

**Ansible не подключается по SSH.** Проверьте IP сервера, имя пользователя, сетевой режим VM и разрешение TCP-порта 22. Проверьте вход командой ssh <ПОЛЬЗОВАТЕЛЬ_VM>@<IP_VM>.

**Не открываются доменные имена.** Проверьте строку в файле hosts Windows: в ней должен быть актуальный IP VM и имена docs.practical.test и auth.practical.test.

**Браузер показывает ошибку сертификата.** Убедитесь, что CA-файл получен с управляющего компьютера безопасно и установлен в доверенное хранилище клиента. Затем перезапустите браузер.

**Контейнер перезапускается или не healthy.** На сервере выполните sudo docker compose ps, затем изучите журнал нужного сервиса через sudo docker compose logs --tail 100 <ИМЯ_СЕРВИСА>. Проверьте свободную RAM и место на диске командами free -h и df -h.

**Outline не завершает вход через Authentik.** Сверьте redirect URI, issuer, slug outline, Client ID и Client Secret. После изменения .env пересоздайте контейнер Outline.

**После перезапуска VM изменился IP.** Снова выполните hostname -I в Ubuntu VM и обновите строку в файле hosts Windows.

## Защита секретов и данных

- Не публикуйте .env, пароли, OIDC Client Secret, приватные SSH-ключи, файлы *.key, *.pem, локальный inventory и резервные копии.
- Значения SECRET_KEY и UTILS_SECRET Outline должны оставаться постоянными. Их смена может сделать сохранённые зашифрованные данные недоступными.
- Не открывайте наружу порты PostgreSQL, Redis, Prometheus и Grafana. Для администрирования VM подключайтесь по SSH из Ubuntu WSL.

## Официальные ссылки

- [Ubuntu Server 24.04 LTS ISO](https://releases.ubuntu.com/24.04/)
- [Установка Ubuntu Server](https://ubuntu.com/tutorials/install-ubuntu-server)
- [Системные требования Ubuntu Server](https://ubuntu.com/server/docs/reference/installation/system-requirements/)
- [VMware Workstation Pro: загрузка и лицензирование](https://knowledge.broadcom.com/external/article/368667/download-and-license-vmware-desktop-hypervisor.html)
- [Установка WSL](https://learn.microsoft.com/windows/wsl/install)
- [Установка Ansible](https://docs.ansible.com/projects/ansible/latest/installation_guide/)
- [Документация Docker Compose](https://docs.docker.com/compose/)
- [Outline: Self-hosting](https://docs.getoutline.com/s/hosting/doc/docker-7pfeLP5a8t)
- [Outline: OIDC](https://docs.getoutline.com/s/hosting/doc/oidc-8CPBm6uC0I)
- [Authentik: Outline integration](https://docs.goauthentik.io/integrations/services/outline/)
