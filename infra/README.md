# Скидки: RDS + Lambda + сайт

## Что изменилось
| Часть | Изменение |
|---|---|
| `MyApp` (API) | Подключение к SQL Server на **RDS** через `ConnectionStrings__DefaultConnection`. При старте выполняется `Database.MigrateAsync()` — на пустом RDS создаются база и таблицы. Новая колонка `Products.OriginalPrice` (миграция `OriginalPrice`). `PUT /api/products/{id}`: `price` — всегда **базовая** цена, во время скидки API сам пересчитывает цену со скидкой. |
| `aws-lambda/discount-sceduler` | Если сейчас внутри `[DiscountStart; DiscountEnd)` — `OriginalPrice = Price`, `Price = Price * 0.7`, `IsDiscountActive = 1`. Если период закончился или изменён — `Price = OriginalPrice`, `OriginalPrice = NULL`, `IsDiscountActive = 0`. Обе операции в одной транзакции. Процент — переменная `DISCOUNT_PERCENT` (по умолчанию 30). |
| `infra/deploy-aws.sh` | Создаёт RDS (SQL Server Express), security groups, IAM-роль, Lambda (в VPC) и правило EventBridge `rate(5 minutes)`. |
| Сайт | Скидка активна: ~~базовая цена~~ - **цена со скидкой**. Не активна: только цена. В формах добавлены поля Discount start / Discount end (раньше задать период с сайта было нельзя, а редактирование стирало даты). |

Цены с активной скидкой хранятся в `Price`, поэтому `OriginalPrice` заполнен **только пока скидка активна**.

## Развёртывание в AWS
1. Откройте **AWS CloudShell** (регион `eu-north-1`) и загрузите в него `infra/deploy-aws.sh`, `infra/destroy-aws.sh` и `aws-lambda/discount-sceduler/discount-scheduler.zip`.
2. Запустите (пароль: от 8 символов, без `/`, `@`, `"` и пробелов):
   ```bash
   DB_PASSWORD='Str0ng-Passw0rd' ./deploy-aws.sh discount-scheduler.zip
   ```
   Скрипт ждёт RDS 10–20 минут и в конце печатает строку подключения для API. Доступ к RDS открыт только для Lambda и вашего текущего IP (`MY_IP`, определяется автоматически). Для API на EC2/Beanstalk добавьте его security group в `fsda-products-rds-sg` (порт 1433).
3. Задайте строку подключения API и запустите его один раз — он создаст базу и таблицы:
   ```bash
   export ConnectionStrings__DefaultConnection='Server=<endpoint>,1433;Database=ProductsDb;User Id=adminuser;Password=...;Encrypt=True;TrustServerCertificate=True'
   dotnet run --project MyApp
   ```
   (или `dotnet user-secrets set "ConnectionStrings:DefaultConnection" "..."`). До первого запуска API Lambda пишет в лог «Cannot open database» — это нормально.
4. Проверка: создайте товар с Discount start = сейчас, Discount end = через час. В течение 5 минут цена на сайте станет «~~10.00~~ - 7.00». Вручную запустить Lambda: `aws lambda invoke --function-name fsda-products-discount-scheduler out.json && cat out.json`; логи — CloudWatch `/aws/lambda/fsda-products-discount-scheduler`.
5. Когда проект больше не нужен: `./destroy-aws.sh` (RDS платный, пока существует).

## Безопасность
* Ключи AWS (`AccessKey`/`SecretKey`) и пароли нельзя хранить в репозитории и присылать в чатах. Ключ из задания считайте скомпрометированным: IAM → Users → Security credentials → **Deactivate/Delete**, создайте новый. Скрипты в этой папке ключей не требуют: запускайте их из CloudShell под своим входом.
* `aws-lambda/discount-sceduler/.env` раньше лежал в репозитории; теперь есть `.env.example`, а `.env` в `.gitignore`. Если в старом `.env` были реальные пароли — смените их (они остались в истории git).
* Для API лучше роль IAM у сервиса (EC2/Beanstalk) вместо ключей в `appsettings.json`.
