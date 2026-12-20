# Каталог перевірок

Єдиний повний вхід: `bash Tests/run-regression.sh`. Першим запускається Swift Package (`swift test` окремо для швидкого локального прогону). XCTest використовує справжні моделі та індекс із `Finora/Domain/Ledger/`, без їх копіювання. Старі імена скриптів збережені для сумісності, але каталог організований за функціями. Один скрипт може охоплювати кілька тем; це не повна специфікація кожного assertion.

| Тема | Основні перевірки |
|---|---|
| Ledger, рахунки, фінансові звіти | `main.swift`, `check-model.sh`, `check-finami.sh`, `check-51.sh`, `check-52.sh`, `check-53.sh`, `check-build63-receipts.sh`, `check-stable-safety.sh` |
| Імпорт, виписки, звірка | `check-privat.sh`, `check-532.sh`, `check-54.sh`, `check-60.sh`, `check-61.sh`, `check-611.sh`, `check-62.sh` |
| Графіки розстрочок і дати платежів | `check-installment-schedule.sh`, `check-build107-schedule.sh`, `check-build111.sh`, `check-51.sh`, `check-stable-safety.sh` |
| OCR та банківські макети | `check-preview4.sh`, `check-build60-ocr.sh`, `check-build64-brand-ocr.sh`, `check-build64-ocr-geometry.sh`, `check-build67-ocr.sh`, `check-build69-review.sh` |
| Автоматизація, Apple Pay, сповіщення банків і дублі | `main.swift`, `check-model.sh`, `check-build107-capture.sh`, `check-build108-capture.sh`, `check-preview102.sh`, `check-preview103.sh`, `check-stable-safety.sh` |
| Збереження, відновлення, шифрування | `check-load-database.sh`, `check-storage-recovery.sh`, `check-encryption-macos.sh`, `check-stable-safety.sh` |
| Продуктивність | `check-build62-optimization.sh`, `check-build53.sh`, `check-stable-safety.sh` |
| Дизайн, налаштування, іконки | `check-design3-integration.sh`, `check-build51.sh`, `check-build52.sh`, `check-build55.sh`, `check-build56.sh`, `check-build63-layout.sh`, `check-build64-assets.py` |
| Ліміт дня, прогноз, помічник, підказки категорій, місячні нагадування | `check-build108-assistant.sh`, `check-build109.sh`, `check-build111.sh` |
| Регулярні платежі й майбутні зобов’язання | `check-build109.sh`, `check-build111.sh`, `check-52.sh` |
| Health Check | `check-build112.sh`, `check-build114.sh` |
| Cash Flow | `check-build113.sh`, `check-build114.sh`, `check-build115.sh`, `check-build116.sh`, `check-54.sh` |
| Договори, скасування розрахунків, ревізії, єдине місце зміни сценарію | `check-build115.sh`, `check-build116.sh` |
| Застарілі чернетки, типізовані команди, нагадування зі сповіщеннями, позначки незавершених записів | `check-build118.sh`, `check-build117.sh` |
| Оплати, скасування, відповіді у вхідних, схожі операції та звірка балансу через команди | `check-build119.sh`, `check-51.sh`, `check-model.sh` |
| Вісім дизайнів із референсів, Original без змін, старі дизайни замінено один раз, приватність | `check-build126.sh` |
| Тест основного дизайну є в галереї, але ніколи не стоїть за замовчуванням | `check-build125.sh` |
| Тема дизайну на всіх сторінках і приховані суми, які завжди можна показати знову | `check-build124.sh` |
| Платежі без курсу й усі їхні дати, неповна історія, приховані заголовки та порядок категорій, частини згрупованого переказу | `check-build122.sh` |
| Нові головні екрани: залишок за днями, прогноз до кінця місяця, кольори й частини місяця; банк схожої операції та назва платежу | `check-build121.sh` |
| Баланс на момент, змінені схожі й вибрані операції, видалені записи, службові списки | `check-build120.sh`, `check-build117.sh` |
| Швидкість на 10–100 тис. операцій: окремий запуск на Mac, не входить у регресію | `benchmark-large-database.sh` |
| Фонове збереження, збої запису й автоматичні платежі | `check-build117.sh`, `check-storage-recovery.sh`, `check-model.sh` |
| Експорт та планування | `check-export-report.sh`, `check-report-chart.sh`, `check-preview9.sh`, `check-preview10.sh`, `check-preview104.sh`, `check-preview105.sh` |
| Поведінка інтерфейсу | `UITests/FinamiUITests.swift` (56 сценаріїв; Xcode/iOS Simulator) |

Локальний прогін компілює Foundation-ядро та окремі виробничі методи через тестові адаптери; перевірка SwiftUI-синтаксису не є збіркою iOS. SHA-256/CryptoKit, реальний Vision та UI-тести виконуються в Apple-середовищі. Не вносити фінансові дані користувача в тестові фікстури. Нові журнали зберігати окремо від коду, у CI-артефактах.
