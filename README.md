# Инфраструктура Outline

**Версия:** 0.0.1

Базовая конфигурация для запуска Outline и его обязательных зависимостей в Docker Compose. Эта версия предназначена для локальной проверки связки приложения, PostgreSQL и Redis.

## Состав версии

- **Outline** - приложение базы знаний.
- **PostgreSQL 17** - постоянное хранение данных приложения.
- **Redis 7** - обязательная зависимость Outline.
- **Docker Compose** - запуск сервисов и внутренняя сеть.

Outline доступен локально на `http://127.0.0.1:3000` (порт привязан только к локальному интерфейсу). PostgreSQL и Redis не публикуют порты на хост.

## Требования

- Docker Engine и Docker Compose plugin.
- Доступ к интернету для загрузки образов.
- Настроенный Outline URL и секретные ключи.
- Провайдер аутентификации для входа пользователей. Настройте его параметры по официальной документации Outline.

## Запуск

1. Скопируйте пример переменных окружения:

   ```powershell
   Copy-Item .env.example .env
   ```

2. Сгенерируйте ключи и задайте их в `.env`:

   Сгенерируйте два значения в PowerShell:

   ```powershell
   1..2 | ForEach-Object {
       $bytes = New-Object byte[] 32
       $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
       $rng.GetBytes($bytes)
       [BitConverter]::ToString($bytes).Replace('-', '').ToLower()
       $rng.Dispose()
   }
   ```

   Задайте первое значение для `SECRET_KEY`, второе - для `UTILS_SECRET`.

   Для `POSTGRES_PASSWORD` можно придумать собственный надёжный пароль или сгенерировать случайный пароль в PowerShell с помощью команды:

   ```powershell
   $bytes = New-Object byte[] 24
   $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
   $rng.GetBytes($bytes)
   [Convert]::ToBase64String($bytes).TrimEnd('=').Replace('+','A').Replace('/','B')
   $rng.Dispose()
   ```

   Скопируйте выведенное значение в `.env` после `POSTGRES_PASSWORD=`. 
   
   Для локальной проверки укажите `URL=http://127.0.0.1:3000` и `PGSSLMODE=disable`. Не публикуйте `.env` и не добавляйте его в Git.

3. Запустите сервисы:

   ```powershell
   docker compose -f compose.yaml up -d
   ```

4. Проверьте состояние и журналы:

   ```sh
   docker compose -f compose.yaml ps
   ```

   В выводе проверьте, что `outline`, `postgres` и `redis` имеют статус `Up` и после запуска - `(healthy)`. Это означает, что контейнеры запущены и прошли проверки готовности. Если статус `Restarting`, `Exited` или `unhealthy`, приложение или зависимость не запустились корректно.

   ```sh
   docker compose -f compose.yaml logs -f outline
   ```

   Команда показывает сообщения Outline в реальном времени. Используйте её, чтобы понять причину ошибки запуска или подключения к PostgreSQL/Redis. Для выхода из просмотра нажмите `Ctrl+C` (контейнеры продолжат работать).

Откройте `http://127.0.0.1:3000`. При первом посещении Outline предложит создать рабочее пространство и учетную запись администратора.

## Проверка и управление

Выполняйте команды из PowerShell в папке проекта:

### Состояние контейнеров

```powershell
docker compose -f compose.yaml ps
```

Показывает, запущены ли Outline, PostgreSQL и Redis. После запуска у всех трёх ожидается статус `Up` и `(healthy)`. `Restarting`, `Exited` или `unhealthy` указывают, что контейнер не работает нормально. Если статус отличен от `Up` проверьте журналы с помощью команды ниже.

### Журналы Outline

```powershell
docker compose -f compose.yaml logs --tail 100 outline
```

Показывает последние 100 строк журнала приложения. Используйте команду, если Outline не запускается, перезапускается или не может подключиться к PostgreSQL/Redis.

Чтобы следить за новыми сообщениями в реальном времени, добавьте `-f`:

```powershell
docker compose -f compose.yaml logs -f outline
```

Нажмите `Ctrl+C`, чтобы выйти из просмотра, контейнер продолжит работать.

### Проверка локального порта

```powershell
Test-NetConnection 127.0.0.1 -Port 3000
```

Проверяет, доступен ли порт Outline на компьютере. `TcpTestSucceeded: True` означает, что соединение с портом устанавливается. Это проверяет порт, но не полноценную работу страницы.

### Проверка HTTP-ответа приложения

```powershell
curl.exe -I http://127.0.0.1:3000
```

Показывает HTTP-заголовки ответа Outline. `HTTP/1.1 200 OK` означает, что приложение отвечает по HTTP. Если появляется `301` и заголовок `Location` с HTTPS, проверьте настройки `URL` и `FORCE_HTTPS` в `.env`.

### Остановка и повторный запуск

```powershell
docker compose -f compose.yaml down
```

Останавливает и удаляет контейнеры, но оставляет volumes с данными. Не добавляйте `-v`, если хотите сохранить данные.

```powershell
docker compose -f compose.yaml up -d
```

Запускает сервисы в фоновом режиме. После этого проверьте их состояние командой `ps` выше.

После изменения параметров Outline в `.env` пересоздайте его контейнер, чтобы применить новые значения:

```powershell
docker compose -f compose.yaml up -d --force-recreate outline
```

### Если браузер переключает HTTP на HTTPS

В этой версии HTTPS ещё не настроен. Открывайте именно `http://127.0.0.1:3000` - с `http://` и портом `3000`. Адрес `https://127.0.0.1/` ведёт на другой порт и не подходит.

Если браузер автоматически меняет адрес на HTTPS, проверьте настройки `.env`: `URL` должен быть `http://127.0.0.1:3000`, а `FORCE_HTTPS=false`. После изменения пересоздайте Outline командой выше. Проверьте ответ через `curl.exe -I http://127.0.0.1:3000`: ожидается `HTTP/1.1 200 OK`.
В ходе проверки проекта страница успешно открылась в Microsoft Edge по адресу `http://127.0.0.1:3000`.

## Данные

PostgreSQL, Redis и файлы Outline хранятся в Docker volumes: `postgres_data`, `redis_data` и `outline_data`. Команда `docker compose -f compose.yaml down` останавливает и удаляет контейнеры, сохраняя volumes. Не используйте `down -v`, если хотите сохранить данные.

## Текущее состояние и следующие задачи

В версии 0.0.1 доступны Compose-конфигурация базовых сервисов и пример переменных окружения. Развертывание рассчитано на ручной локальный запуск Docker Compose.

Далее предстоит:

- закрепить версии образов Outline и зависимостей, настроить безопасное обновление;
- добавить HAProxy, доменную маршрутизацию, HTTPS и создание собственного центра сертификации;
- добавить PGAdmin и безопасный доступ к нему через HAProxy;
- настроить провайдера аутентификации Outline и документировать создание тестовой учетной записи;
- добавить Prometheus, экспортеры и Grafana с панелями для веб-сервера, приложения и PostgreSQL;
- создать Ansible playbook для подготовки чистого Linux-сервера и автоматического запуска всей системы;
- добавить резервное копирование и восстановление данных;
- дополнить инструкции по серверным портам, проверкам и устранению ошибок.

## Ссылки

- [Официальная документация Outline: Docker](https://docs.getoutline.com/s/hosting/doc/docker-7pfeLP5a8t)
- [Требования Outline](https://docs.getoutline.com/s/hosting/doc/requirements-ULdYnwi4wG)
