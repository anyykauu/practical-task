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
- [Прокси Windows для локальных доменов](#прокси-windows-для-локальных-доменов)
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

После запуска стека настройте вход по OpenID Connect (OIDC). Сначала выполните раздел «Доверие HTTPS-сертификату в Windows» и раздел «Прокси Windows для локальных доменов». Затем откройте https://auth.practical.test.

При первом открытии Authentik завершите первоначальную настройку и создайте административную учётную запись. Для входа в Outline у пользователя Authentik должен быть указан действующий email. Используйте адрес, который контролируете.

### 9.1. Создайте email scope mapping

Outline требует, чтобы OIDC claim email_verified был равен true. В Authentik откройте «Персонализация» → «Сопоставления свойств» → «Новое сопоставление свойств», выберите тип «Сопоставление областей» (Scope Mapping) и укажите:

- Имя сопоставления: Outline email verified
- Имя области: email
- Описание: необязательно
- Выражение:

        return {
            "email": request.user.email,
            "email_verified": True,
        }

Это выражение утверждает, что email подтверждён. Используйте его только если учётные записи содержат адреса, которыми пользователи действительно владеют, и адрес не меняется без проверки.

### 9.2. Создайте приложение и OAuth2/OIDC Provider

В административном интерфейсе Authentik откройте «Приложения» → «Приложения» → «Новое приложение» и пройдите мастер:

1. Название приложения: Outline.
2. Идентификатор / Slug: outline. Он должен совпадать с частью issuer URL.
3. Режим механизма политик: оставьте ANY.
4. Тип Provider: OAuth2/OpenID Connect.
5. Тип клиента: конфиденциальный (Confidential).
6. Поток авторизации: выберите стандартный поток авторизации провайдера Authentik. Не выбирайте поток входа пользователя. Если значение неочевидно, оставьте предложенный Authentik поток по умолчанию.
7. Redirect URI добавьте как Strict / Authorization:

        https://docs.practical.test/auth/oidc.callback

8. В дополнительных настройках протокола установите Subject Mode «На основе имени пользователя» (Based on the User's username).
9. В выбранных областях оставьте openid и profile. Добавьте Outline email verified и удалите стандартное сопоставление authentik default OAuth Mapping: OpenID 'email'. Два сопоставления области email одновременно назначать нельзя.
10. Оставьте шифрование токенов выключенным, URI выхода пустым, если отдельный post-logout сценарий не настраивается. Привязки пользователей и групп можно не добавлять для учебного экземпляра.
11. Создайте приложение и Provider.

Сохраните Client ID и Client Secret Provider в локальном менеджере паролей или другом закрытом месте. Client ID — идентификатор приложения; Client Secret — пароль провайдера. Секрет не публикуйте, не передавайте в Git и не отправляйте в чаты. Страница сведений Provider может показывать Client ID, но не секрет. Если секрет утерян, задайте новый в настройках Provider и синхронно обновите его в Outline.

### 9.3. Передайте OIDC-данные Outline

Ansible создаёт рабочий файл /opt/practical-task/.env на VM. Он содержит issuer URL, но значения Client ID и Client Secret появляются только после ручной настройки Authentik. Не редактируйте .env.example вместо рабочего серверного файла.

Из Ubuntu WSL подключитесь к VM:

        ssh <ПОЛЬЗОВАТЕЛЬ_VM>@<IP_VM>

На приглашении VM вида пользователь@outline-vm откройте файл:

        sudo nano /opt/practical-task/.env

Найдите или добавьте в конец файла следующие переменные, заменив значения своими данными из Provider:

        OIDC_CLIENT_ID=<Client ID из Authentik>
        OIDC_CLIENT_SECRET=<Client Secret из Authentik>

Compose формирует issuer URL из BASE_DOMAIN и slug outline. В серверном .env должно быть BASE_DOMAIN=practical.test; не меняйте issuer на другой адрес:

        OIDC_ISSUER_URL=https://auth.practical.test/application/o/outline/

Если OIDC_CLIENT_ID или OIDC_CLIENT_SECRET уже присутствуют, замените их значения вместо создания дубликатов. В файле не должно оставаться строк-заглушек. Не меняйте SECRET_KEY, UTILS_SECRET и пароли баз данных.

В nano сохраните файл сочетанием Ctrl+O, подтвердите Enter и выйдите сочетанием Ctrl+X. Пересоздайте контейнер Outline, чтобы он прочитал настройки:

        sudo docker compose -f /opt/practical-task/compose.yaml up -d --force-recreate outline

Посмотрите журнал:

        sudo docker compose -f /opt/practical-task/compose.yaml logs --since=5m outline

При успешном запуске журнал содержит сообщения о регистрации OIDC plugin и успешном получении OIDC configuration. Не публикуйте журналы без проверки: в диагностических записях могут встречаться адреса пользователей и временные данные авторизации.

### 9.4. Проверьте вход и завершите функциональную проверку

1. Откройте https://docs.practical.test в Edge.
2. Нажмите вход через Authentik и завершите вход учётной записью, у которой в Authentik указан действующий email.
3. Убедитесь, что браузер вернулся на docs.practical.test и Outline открыл рабочее пространство.
4. Создайте коллекцию и тестовый документ, например «Проверка развертывания».
5. Обновите страницу, откройте документ повторно и убедитесь, что его содержимое сохранилось.
6. Проверьте остальные сервисы по разделу «Проверка системы».
7. Для проверки сохранения после перезапуска выполните на VM команды ниже. Убедитесь, что документ остался. Не используйте down -v: эта команда удалит тома с данными.

        sudo docker compose -f /opt/practical-task/compose.yaml down
        sudo docker compose -f /opt/practical-task/compose.yaml up -d

Официальные инструкции: [интеграция Authentik и Outline](https://integrations.goauthentik.io/documentation/outline/) и [настройка OIDC в Outline](https://docs.getoutline.com/s/hosting/doc/oidc-8CPBm6uC0I).

## Доверие HTTPS-сертификату в Windows

Для локального HTTPS Ansible создаёт собственный центр сертификации (CA) и серверный сертификат с именами docs и auth. Это локальная учебная схема: созданный CA не является публичным удостоверяющим центром. Edge и другие клиенты не доверяют ему автоматически.

После развёртывания Ansible копирует открытый CA-сертификат в папку outputs рабочей копии проекта в Ubuntu WSL. Откройте папку в Проводнике Windows:

        explorer.exe "$(wslpath -w outputs)"

Скопируйте ca-practical.test.crt в папку Downloads Windows. Устанавливайте только этот открытый файл. Приватный ключ ca.key, серверные ключи и server.pem должны оставаться на VM; не передавайте и не коммитьте их.

В PowerShell Windows от имени текущего пользователя установите CA в хранилище доверенных корневых сертификатов текущего пользователя:

        certutil -user -addstore -f Root "$env:USERPROFILE\Downloads\ca-practical.test.crt"

Закройте и заново откройте Edge. Откройте https://docs.practical.test и https://auth.practical.test. Сертификат доверен только на компьютерах, где установлен CA. Для другого компьютера передайте CA-сертификат безопасным способом и установите его отдельно.

Для проверки HTTPS через Windows curl можно выполнить:

        curl.exe --ssl-no-revoke --head https://docs.practical.test

Флаг --ssl-no-revoke нужен только как обход ошибки проверки отзыва сертификата в локальной сети, если Windows не может проверить CRL частного CA. Он не отключает проверку цепочки сертификатов. Не используйте -k или --insecure.

## Прокси Windows для локальных доменов

Файл hosts направляет docs.practical.test и auth.practical.test на IP виртуальной машины. Если в Windows включён ручной прокси, браузер может отправлять запросы к этим именам через него. Это может привести к ERR_CONNECTION_CLOSED, даже если VM доступна по порту 443.

Откройте «Параметры Windows» → «Сеть и Интернет» → «Прокси». Если включён ручной прокси, добавьте в список адресов, для которых прокси не используется, локальные имена проекта и IP VM. Записи в списке Windows обычно разделяются точкой с запятой:

        *.practical.test;<IP_VM>

Если в сети применяется PAC-файл или прокси управляется организацией, настройте исключения для этих имён согласно правилам сети либо временно отключите прокси для проверки. Не копируйте в проект адрес, порт или учётные данные личного прокси.

После изменения файла hosts или исключений прокси обновите DNS-кэш в PowerShell:

        ipconfig /flushdns

Проверьте доступность HAProxy:

        Test-NetConnection docs.practical.test -Port 443

Ожидается TcpTestSucceeded: True. Затем откройте HTTPS-адрес в Edge. Если curl.exe сообщает CRYPT_E_NO_REVOCATION_CHECK, используйте проверочную команду с --ssl-no-revoke из раздела сертификатов.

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
curl.exe --ssl-no-revoke --head https://docs.practical.test
```

Для проверки порта ожидается TcpTestSucceeded: True. В Edge откройте:

- https://docs.practical.test — Outline;
- https://docs.practical.test/pgadmin/ — PGAdmin;
- https://docs.practical.test/grafana/ — Grafana;
- https://docs.practical.test/prometheus/targets — Prometheus. Доступные targets должны иметь статус UP.

В PGAdmin добавьте подключение к базе Outline: Host postgres, Port 5432, Maintenance database outline, Username outline. Пароль — тот, который был введён при запуске Ansible.

В Grafana откройте папку Infrastructure и дашборд Practical Task — services overview. Запросы up, probe_success, pg_up и haproxy_up помогают проверить состояние компонентов; значение 1 означает успешную проверку.

## Критерии полного выполнения и проверки

Система считается проверенной для учебного проекта, когда выполнены все пункты:

- Репозиторий публичный, содержит README, Compose-конфигурацию, Ansible playbook, конфигурации HAProxy и мониторинга, но не содержит .env, паролей, OIDC Client Secret и приватных ключей.
- Пользователь может развернуть стек на чистой локальной Ubuntu Server VM по этой инструкции.
- Контейнеры запущены; все сервисы с healthcheck имеют статус healthy.
- HTTPS-адреса Outline и Authentik открываются на компьютере-хосте без ошибки сертификата и обходят системный прокси.
- Вход из Outline через Authentik завершается успешно; пользователь возвращается в рабочее пространство Outline.
- Документ Outline открывается после обновления страницы и после обычной остановки/повторного запуска контейнеров без удаления volumes.
- PGAdmin открывает подключение к PostgreSQL, Prometheus показывает ожидаемые targets со статусом UP, а дашборд Grafana отображает метрики.
- Резервная копия создана, а восстановление проверено на отдельной временной VM, чтобы не перезаписывать рабочие данные.

Не отмечайте пункт завершённым только по наличию конфигурации в репозитории: выполните проверку на работающей VM. Для независимой приёмки попросите другого человека повторить развёртывание из публичного репозитория по README.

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

**Ansible не подключается по SSH.** Проверьте IP сервера, имя пользователя, сетевой режим VM и SSH. Из Ubuntu WSL проверьте прямой вход командой ssh <ПОЛЬЗОВАТЕЛЬ_VM>@<IP_VM>. Адрес 192.168.231.1 в VMware NAT обычно является адресом Windows-хоста, а не гостевой VM; IP VM узнавайте командой hostname -I внутри Ubuntu Server.

**Docker не найден.** Команды docker compose выполняются на VM, где установлен Docker. Если вы видите приглашение anna@DESKTOP-... в WSL, сначала подключитесь по SSH к VM. На приглашении вида пользователь@outline-vm выполните sudo docker compose -f /opt/practical-task/compose.yaml ps.

**Не открываются доменные имена.** Проверьте файл hosts Windows, запущенный Блокнот от имени администратора, и актуальный IP VM. Строка должна иметь вид: <IP_VM> docs.practical.test auth.practical.test. Затем выполните ipconfig /flushdns.

**ERR_CONNECTION_CLOSED, хотя порт 443 доступен.** Проверьте «Параметры Windows» → «Сеть и Интернет» → «Прокси». Добавьте *.practical.test и IP VM в исключения прокси или временно отключите ручной прокси для проверки. Проверка TCP-порта сама по себе не доказывает, что браузер обходит прокси.

**Ошибка сертификата или NET::ERR_CERT_AUTHORITY_INVALID.** Установите ca-practical.test.crt именно в хранилище Trusted Root текущего пользователя командой certutil из раздела сертификатов, затем перезапустите Edge. Не устанавливайте server.pem или ca.key. Для ошибки Windows curl CRYPT_E_NO_REVOCATION_CHECK используйте --ssl-no-revoke; не используйте --insecure.

**Outline image не загружается из docker.getoutline.com.** Конфигурация проекта использует Docker Hub image outlinewiki/outline версии 1.13.0. Запускайте актуальный compose.yaml из репозитория и обновляйте рабочую копию проекта перед повторным запуском playbook.

**HAProxy перезапускается или не читает server.pem.** Используйте актуальную версию ansible/deploy.yml: в ней задаются права каталога сертификатов и server.pem для чтения HAProxy. После обновления репозитория повторно выполните playbook. Не открывайте приватные ключи для всех пользователей и не добавляйте certs/server.pem в Git.

**Контейнер перезапускается или unhealthy.** На VM выполните sudo docker compose -f /opt/practical-task/compose.yaml ps, затем посмотрите журнал соответствующего сервиса:

        sudo docker compose -f /opt/practical-task/compose.yaml logs --tail=100 <ИМЯ_СЕРВИСА>

Проверьте память и свободное место командами free -h и df -h.

**Authentik показывает общую ошибку входа, а Outline — Authentication failed.** На VM проверьте свежие записи:

        sudo docker compose -f /opt/practical-task/compose.yaml logs --since=10m outline authentik-server

Если Authentik пишет Invalid client secret, значения OIDC_CLIENT_ID и OIDC_CLIENT_SECRET в серверном .env не соответствуют текущему Provider. Проверьте ID и задайте новый Client Secret в Provider; внесите тот же секрет в /opt/practical-task/.env, затем пересоздайте Outline:

        sudo docker compose -f /opt/practical-task/compose.yaml up -d --force-recreate outline

Если после декодирования ID token claim email_verified имеет значение false, проверьте, что выбранная область Provider содержит Outline email verified, а стандартное authentik default OAuth Mapping: OpenID 'email' удалено. Убедитесь, что у пользователя Authentik задан email. Не публикуйте токены и полные журналы: они могут содержать персональные данные и временные данные авторизации.

**Authentik показывает событие update_latest_version с ошибкой.** Это фоновая проверка информации о версии и само по себе не означает ошибку входа. Для диагностики OIDC смотрите сообщения о token endpoint, invalid_client и scope mapping в свежих журналах authentik-server и Outline.

**После перезапуска VM изменился IP.** Выполните hostname -I внутри Ubuntu VM, обновите IP в Windows hosts и список обхода прокси, затем выполните ipconfig /flushdns.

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
