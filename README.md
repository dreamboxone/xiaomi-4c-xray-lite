# Xray Lite for Xiaomi 4C

<div dir="rtl" align="right">

## فارسی

یک firmware سبک و آزمایشی برای **Xiaomi Mi Router 4C (R4CM)** که به همین
روتر اجازه می‌دهد بدون نیاز به دستگاه واسط، ترافیک اینترنت کاربران متصل به
Wi‑Fi و LAN را از Xray عبور دهد.

این پروژه برای سخت‌افزار محدود روتر، شامل ۱۶ مگابایت فلش و ۶۴ مگابایت RAM،
بهینه‌سازی شده است.

## امکانات

- مبتنی بر نسخه رسمی و پایدار OpenWrt
- رابط رسمی و سبک LuCI با نام و ظاهر اصلی OpenWrt
- هسته کم‌حجم Xray داخل firmware
- بدون دانلود Xray پس از هر بار روشن‌شدن روتر
- پشتیبانی از `VLESS + TLS` روی `TCP/RAW`، `WebSocket` و `XHTTP`
- هدایت خودکار ترافیک TCP کاربران Wi‑Fi و LAN
- عبور DNS از اتصال Xray
- صفحه تنظیمات ساده فارسی و انگلیسی
- راهنمای دسترسی به صفحه Xray در صفحه اصلی LuCI
- راه‌اندازی با Paste کردن یک لینک `vless://`
- نمایش وضعیت اتصال و میزان RAM آزاد
- راه‌اندازی مجدد خودکار Xray در صورت توقف سرویس
- بدون GeoIP، GeoSite یا تفکیک ترافیک ایران

## محدودیت‌های نسخه آزمایشی

- فقط یک اتصال VLESS را می‌توان فعال کرد.
- REALITY، XTLS Vision، VMess، Trojan و subscription فعلاً پشتیبانی نمی‌شوند.
- پراکسی عمومی UDP در این نسخه فعال نیست.
- UDP پورت ۴۴۳ مسدود می‌شود تا مرورگرها به‌جای QUIC از TCP استفاده کنند.
- تماس صوتی، بازی آنلاین و بعضی برنامه‌های وابسته به UDP ممکن است کار نکنند.
- اتصال مستقیم PPPoE در این نسخه پیش‌بینی نشده است؛ بهتر است مودم اینترنت را
  برقرار کند و از طریق DHCP به پورت WAN روتر اینترنت بدهد.

## دریافت firmware

آخرین نسخه آزمایشی را از
[بخش Releases پروژه](https://github.com/dreamboxone/xiaomi-4c-xray-lite/releases)
دریافت کنید.

فقط از فایل مخصوص دستگاه زیر استفاده کنید:

```text
xiaomi_mi-router-4c-squashfs-sysupgrade.bin
```

فایل‌های مربوط به Mi Router 4A، ‏4A Gigabit یا مدل‌های دیگر با این دستگاه
سازگار نیستند.

## نصب روی روتر دارای OpenWrt

1. کامپیوتر را ترجیحاً با کابل شبکه به روتر متصل کنید.
2. از تنظیمات ضروری فعلی نسخه پشتیبان تهیه کنید.
3. وارد رابط OpenWrt شوید.
4. فایل `sysupgrade.bin` مخصوص Mi Router 4C را انتخاب کنید.
5. هنگام نصب این firmware، تنظیمات نسخه قبلی را نگه ندارید.
6. عملیات نصب را آغاز کنید و برق روتر را قطع نکنید.
7. حداقل پنج دقیقه برای نصب و راه‌اندازی مجدد صبر کنید.

## نصب روی firmware اصلی Xiaomi

فایل sysupgrade این پروژه را مستقیماً در پنل اصلی Xiaomi آپلود نکنید.

ابتدا باید مطابق
[راهنمای رسمی Xiaomi Mi Router 4C در OpenWrt](https://openwrt.org/toh/xiaomi/xiaomi_mi_router_4c)
نسخه رسمی OpenWrt را روی دستگاه نصب کنید. پس از راه‌اندازی موفق OpenWrt،
می‌توانید firmware این پروژه را به‌عنوان sysupgrade نصب کنید.

> **هشدار سخت‌افزاری:** صفحه OpenWrt درباره بعضی نمونه‌های مجهز به تراشه فلش
> `Eon EN25QX128` هشدار داده است. پیش از نصب، مدل دقیق دستگاه و روش recovery
> را بررسی کنید.

## راه‌اندازی Xray

1. مودم یا منبع اینترنت را به پورت WAN متصل کنید.
2. به Wi‑Fi یا یکی از پورت‌های LAN روتر وصل شوید.
3. نشانی زیر را در مرورگر باز کنید:

```text
http://192.168.1.1/xray-lite/
```

4. لینک `VLESS + TLS` با نوع `TCP/RAW`، `WebSocket` یا `XHTTP` را در کادر وارد کنید.
5. دکمه «ذخیره و اتصال» را بزنید.
6. وضعیت اتصال و میزان حافظه آزاد را در همان صفحه بررسی کنید.

## نکات پایداری

- فقط یک لینک اتصال وارد کنید.
- تعداد دستگاه‌های هم‌زمان را پایین نگه دارید.
- سرویس‌های سنگین دیگری روی روتر نصب نکنید.
- در صورت ناپایداری، تعداد کاربران و اتصال‌های هم‌زمان را کاهش دهید.
- این firmware هنوز آزمایشی است و باید پیش از استفاده گسترده روی سخت‌افزار
  واقعی آزمایش شود.

## هشدار

نصب firmware سفارشی ممکن است باعث پاک‌شدن تنظیمات یا خرابی دستگاه شود.
مسئولیت نصب و استفاده از این پروژه بر عهده کاربر است. هنگام نصب، برق روتر را
قطع نکنید و پیش از شروع، روش بازیابی دستگاه را آماده داشته باشید.

## تشکر و قدردانی

با سپاس از توسعه‌دهندگان و مشارکت‌کنندگان
[OpenWrt](https://github.com/openwrt/openwrt) برای سیستم‌عامل و زیرساخت این
پروژه، و توسعه‌دهندگان و مشارکت‌کنندگان
[XTLS/Xray-core](https://github.com/XTLS/Xray-core) برای توسعه هسته Xray.

</div>

---

<div dir="ltr" align="left">

## English

An experimental lightweight firmware for the **Xiaomi Mi Router 4C (R4CM)**.
It allows this router to send Internet traffic from connected Wi‑Fi and LAN
devices through Xray without requiring a second device.

The firmware is optimized for the router's limited 16 MB flash and 64 MB RAM.

## Features

- Based on an official stable OpenWrt release
- Official lightweight LuCI interface with the original OpenWrt branding
- Reduced Xray core embedded in the firmware
- No Xray download after each reboot
- `VLESS + TLS` over `TCP/RAW`, `WebSocket` and `XHTTP`
- Automatic transparent routing for LAN and Wi‑Fi TCP traffic
- DNS through the Xray connection
- Small Persian and English configuration page
- Direct Xray setup guidance on the main LuCI overview page
- Setup by pasting one `vless://` link
- Connection status and available-memory display
- Automatic Xray service restart
- No Iran traffic separation, GeoIP or GeoSite databases

## Experimental limitations

- Only one VLESS connection can be active.
- REALITY, XTLS Vision, VMess, Trojan and subscriptions are not currently supported.
- General UDP proxying is not enabled.
- UDP port 443 is blocked so browsers fall back from QUIC to TCP.
- Voice calls, online games and UDP-dependent applications may not work.
- Direct PPPoE is not included. The upstream modem should establish the
  Internet connection and provide it to the router's WAN port through DHCP.

## Download

Download the latest experimental firmware from the
[project Releases page](https://github.com/dreamboxone/xiaomi-4c-xray-lite/releases).

Use only the image for this exact device:

```text
xiaomi_mi-router-4c-squashfs-sysupgrade.bin
```

Images for the Mi Router 4A, 4A Gigabit and other Xiaomi models are not
compatible.

## Installation when OpenWrt is already installed

1. Connect a computer to the router, preferably using Ethernet.
2. Back up any settings you need.
3. Open the OpenWrt administration interface.
4. Select the Mi Router 4C `sysupgrade.bin` image.
5. Do not preserve settings from an older firmware.
6. Start the upgrade and do not disconnect power.
7. Allow at least five minutes for installation and reboot.

## Installation from Xiaomi stock firmware

Do not upload this project's sysupgrade image directly through Xiaomi's stock
web interface.

First install official OpenWrt by following the
[OpenWrt Xiaomi Mi Router 4C device guide](https://openwrt.org/toh/xiaomi/xiaomi_mi_router_4c).
After OpenWrt boots successfully, install this project's image as a sysupgrade.

> **Hardware warning:** The OpenWrt device page warns about some units fitted
> with an `Eon EN25QX128` flash chip. Confirm the exact hardware and prepare a
> recovery method before installing.

## Xray setup

1. Connect the modem or Internet source to the WAN port.
2. Connect to the router through Wi‑Fi or LAN.
3. Open:

```text
http://192.168.1.1/xray-lite/
```

4. Paste a `VLESS + TLS` link using `TCP/RAW`, `WebSocket` or `XHTTP`.
5. Select **Save and connect**.
6. Check the connection state and available memory on the same page.

## Stability recommendations

- Configure only one connection.
- Keep the number of simultaneous devices low.
- Do not install other memory-intensive services.
- Reduce the number of users and connections if instability occurs.
- This firmware remains experimental and requires real-device testing before
  broad deployment.

## Warning

Installing custom firmware can erase settings or damage the device. You are
responsible for installing and using this project. Never disconnect power
during installation and prepare a recovery procedure beforehand.

## Acknowledgements

Special thanks to the developers and contributors of
[OpenWrt](https://github.com/openwrt/openwrt) for the operating system and
build infrastructure, and
[XTLS/Xray-core](https://github.com/XTLS/Xray-core) for the Xray core.

</div>

---

<div dir="rtl">

## 💚 حمایت از این پروژه

اگر این پروژه به کارتان آمده، می‌توانید با واریز تتر از آن حمایت کنید:

**USDT (تتر) — فقط شبکه BEP20 (BSC)**

</div>

```
0x56daaa6b76d88ee0c8dba8042121f4b77de0a813
```

<div dir="rtl">

> ⚠️ این آدرس فقط برای واریز تتر در شبکه BEP20 (BSC) است. واریز ارز دیگر یا از شبکه دیگر به این آدرس از دست می‌رود.

</div>
