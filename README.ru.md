# TG WEB GUARD

[English](README.md)

Установщик [Telegram WEB Proxy](https://github.com/telegramdesktop/tproxy-server) с HTTPS, страницей-заглушкой и настраиваемой защитой сервера.

## Требования

- Чистый VPS, выделенный под прокси, с Debian 12+ или Ubuntu 22.04+ (x86_64, systemd).
- Доступ по SSH от имени `root`. Локальный доступ только для доверенных пользователей.
- Не менее 2 ГиБ свободного места на `/` и 768 МиБ на `/var/tmp` или `/tmp` с разрешённым запуском программ. Рекомендуется не менее 1 ГиБ ОЗУ и подкачка (swap).
- Домен и электронная почта для TLS-сертификатов.

Направьте DNS-запись A на публичный IPv4-адрес сервера. Записи AAAA, если они есть, должны указывать на рабочие IPv6-адреса сервера.

Разрешите SSH и TCP-порты 80 и 443 в файрволле провайдера. Не открывайте порты 2398, 8080, 8081 и 8888 для внешних подключений. Все шесть портов прокси должны быть свободны (TCP и UDP).

## Установка

> [!IMPORTANT]
> Эта ветка предназначена для разработки. Для обычной установки используйте инструкцию в [main](https://github.com/itsplaqlv/tg-web-guard/tree/main).

Ознакомьтесь с [bootstrap.sh](https://github.com/itsplaqlv/tg-web-guard/blob/dev/bootstrap.sh) и [install.sh](https://github.com/itsplaqlv/tg-web-guard/blob/dev/install.sh), подключитесь по SSH от имени `root` и выполните весь блок:

```bash
bash -c '
[[ $EUID -eq 0 ]] || { echo "Run as root." >&2; exit 1; }
if ! command -v curl >/dev/null || [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then
    apt-get -o APT::Update::Error-Mode=any update &&
    DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=120 install -y --no-remove --no-install-recommends curl ca-certificates &&
    update-ca-certificates || exit 1
fi
s=$(curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 120 https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/dev/bootstrap.sh) &&
[[ -n $s ]] && bash -n <<<"$s" && bash -s -- --dev <<<"$s"
'
```

1. Введите домен (без `https://` и пути) и электронную почту.
2. Выберите настройки (`Y` для согласия, `N` для отказа, Enter для ответа по умолчанию). Подтвердите `Proceed` ответом `Y`.
3. При включении нового файрволла не закрывайте текущий сеанс SSH. Подтвердите `Second SSH session connected` в течение 3 минут только после успешного второго подключения.
4. Сохраните ссылку на прокси и не передавайте её посторонним. Откройте её в клиенте Telegram с поддержкой WEB Proxy.

## Настройки

- Обновление системных пакетов и автоматические обновления безопасности.
- UFW с возможностью блокировки ping.
- Fail2Ban и усиление защиты SSH.
- Удаление ненужных пакетов APT и очистка кеша пакетов.

Для Fail2Ban на Ubuntu требуется репозиторий Universe. Усиление защиты SSH не меняет способов аутентификации. После обновления системы может потребоваться перезагрузка. Системные обновления не обновляют прокси и Caddy.

## Страница-заглушка

> [!WARNING]
> Используйте собственный `index.html`. Страница из репозитория служит примером. Одинаковые страницы упрощают распознавание серверов. Собственная страница не гарантирует защиту от сетевых блокировок.

Замените `/srv/tproxy-site/index.html` через SFTP (например, WinSCP) на доступный для чтения HTML-файл без внешних зависимостей. Перезапустите службу от имени `root`:

```bash
systemctl restart tproxy-server.service
```

## Восстановление

Если установка прервалась и состояние было сохранено, устраните ошибку и выполните от имени `root`:

```bash
bash -c 's=$(curl -fsSL --proto =https --proto-redir =https --connect-timeout 15 --max-time 120 https://raw.githubusercontent.com/itsplaqlv/tg-web-guard/dev/bootstrap.sh) && [[ -n $s ]] && bash -n <<<"$s" && bash -s -- --dev --resume <<<"$s"'
```

Домен и секрет сохраняются. Изменение настроек не отменяет предыдущие изменения.

Журналы: `/var/log/tg-web-guard/`.

## Лицензия

Установщик распространяется по лицензии [MIT](LICENSE). На сторонние компоненты и пример страницы распространяются их собственные условия использования.
