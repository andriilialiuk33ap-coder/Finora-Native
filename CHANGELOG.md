# Виправлення після перевірки збірок · 23.12.2026

**Позначена оплата з іншою сумою.** Якщо позначено одну суму, а банк списав трохи іншу (наприклад, з комісією), Finami показує обидві й питає, чи це та сама оплата. Раніше таке списання могло зменшити борг удруге. Якщо оплата та сама, борг і дата не змінюються, а списана сума зберігається поруч.

**Тести екранів.** Перевірка звірки балансу чекає справжній мінус «−», як його пише застосунок, а не дефіс. На повільній машині GitHub тест чекає на екран до 45 секунд замість 15.

**Кнопка «Готово».** Коли з поля з літерами переходиш до суми, клавіатура ще раз запитує свою кнопку «Готово».

**Збірка на GitHub.** Тести, які не вдається зупинити, більше не тримають збірку до ліміту часу.

**Розстрочки.** Копійка, що лишається від округлення, входить в останній платіж. Раніше через неї з’являвся зайвий платіж наступного місяця. Якщо останній платіж внесено звичною сумою, розстрочка закривається.

**Суми й категорії.** Сума над списком операцій не враховує майбутніх, а з фільтром категорії бере лише потрібну частину розділеної покупки. Повернення за розділену покупку можна віднести до її частини. «Доходи» знаходять ті самі надходження, що й Звіти. «Бюджети й ліміти» показують, скільки вже записано на майбутні дати.

**Операції.** Голосове «12 тисяч 22 грудня» записується як 12 000. Якщо в обміні валют поміняти рахунки місцями, міняються й суми. Скасування оплати підписки повертає попередню ціну. Повторний імпорт з іншою відповіддю про напрям питає, а не додає другий запис.

**Нагадування й тексти.** Минуле нагадування не заважає створити нове. Блок «Доходи та витрати» відкриває Звіти за місяць. На Головній рахуються лише нагадування. «Усі платежі» пояснюють, що сума разом із простроченими. Виправлено «Р.», знак мінуса, день лише з надходженням і назву «Brand Icons».

**Нове.** Після видалення операції внизу десять секунд є кнопка «Повернути»: операція повертається такою, якою була. Через «＋» можна записати борг і створити нагадування. Вікно оплати підставляє рахунок, з якого цей платіж платили минулого разу.

**Світла Premium.** Замість бежевого — біле, а кнопки справді золоті з темним написом.

**Категорії витрат.** На новій Головній з’явився блок із кільцем: чотири найбільші категорії місяця, решта разом і загальна сума. Його можна сховати олівцем. У старому вигляді Головної біля категорії одна іконка замість двох, а суми однакового розміру.

# Нотатки власника · 22.12.2026

**Apple Pay.** Після оплати більше не вискакує вікно «Додано в Finami»: платіж записується мовчки. Сповіщення лишилося лише тоді, коли в платежі немає суми.

**Стилі Premium і Hybrid.** Обидва готові, їх можна вибрати в «Дизайні». Напису «Скоро» більше немає.

**Головна (новий вигляд).** У «Нагадуваннях» дату показано листочком календаря: близька виділена кольором, прострочена червона. З’явився блок «Розстрочки» зі смужкою оплачених платежів. Якщо блоки Головної вже розставлено вручну, його можна додати: олівець, «Додати».

**Усі платежі (новий вигляд).** Угорі сума до кінця місяця, далі прострочені, цей місяць, наступний і пізніші. Вкладка «Календар» показує платежі місяця, навіть якщо у вибраний день їх немає. Сюди можна перейти з вікна «Що оплатити».

**Деталі платежу (новий вигляд).** Велика сума, смужка «сплачено 2 з 6» і чотири кнопки: «Сплачено», «Змінити», «Нагадати», «Ще». Нагадування та історія оплат відкриваються окремими сторінками.

**Рахунки й видимість (новий вигляд).** «Рахунки» мають дві картки: власні кошти та доступний кредит, під кожною її рахунки. У «Видимості рахунків» дві вкладки, «На Головній» і «У Рахунках», з перемикачем біля кожного рахунку.

# Решта виправлень за аудитом · 22.12.2026

**Виписки й імпорт.** Таблиці банків з іншим порядком колонок, датами й числами читаються правильно, а про незрозумілий рядок Finami повідомляє. Якщо у файлі кілька аркушів, видно, який прочитано. Покупка, яку банк провів на кілька днів пізніше, знаходить свій запис. Списання розстрочки, раніше або пізніше за дату, пропонується до потрібного місяця.

**Прогнози, звіти й експорт.** Прогноз не рахує один платіж двічі й не вважає витрати кількох днів звичкою. Заплановані операції та суми в іншій валюті показано окремо. Порівняння місяців бере однакові дні.

**Оплата в іншій валюті.** Платіж у доларах можна сплатити з гривневого рахунку: записується і сума платежу, і те, що справді зняв банк. Якщо ціна підписки змінилася, списання однаково можна прив’язати.

**Повідомлення банків і фото.** Точніше розпізнаються сума, магазин, комісія й останні цифри картки. Сума без слова про операцію не губиться, а чекає на перевірку. Рекламні пропозиції операціями не стають.

**Приховані суми.** Поля з прихованою сумою показують «••••» і кнопку «Ввести нову». Стара сума лишається, доки не введено іншу.

**Блокування.** Блокування тепер закриває екрани зверху, а не прибирає їх: набране не зникає після згортання. Коли людина повертається, Face ID запитується один раз; далі є кнопка «Розблокувати».

**Читання й доступність.** Попередження, доходи та посилання власного кольору темніші у світлій темі. Числа на червоних і зелених днях календаря видно. VoiceOver називає стан дня й кнопки зі значком. Замалі кнопки збільшено до 44 точок.

**Відновлення.** Біля кожної локальної копії видно, скільки в ній операцій і рахунків та коли була остання операція. Зашифровану копію можна відкрити просто з екрана відновлення.

**Київський час.** Дні, місяці й нагадування рахуються за київським часом, навіть якщо iPhone за кордоном. Рядок виписки без часу більше не переходить на попередній день.

**Мінус на картці.** Мінус на звичайній картці показано окремим рядком «Мінус на інших рахунках». До власних коштів і боргу кредитних карток він не входить.

**Видалені рядки виписки.** Якщо операцію з виписки видалено вручну, наступний імпорт її не запише, доки її не ввімкнути. Виписку, видалену цілком, можна імпортувати знову.

**Чернетка операції.** Якщо iOS закрив Finami, поки вводилася нова операція, наступного разу її можна відновити або видалити.

**Дрібне.** Редактор договору пояснює, чому «Зберегти» неактивна, і пропонує рахунок попередньої оплати. Платіж без кінцевої суми можна зробити підпискою. Кнопки черги та копіювання адреси показують результат. «Уточнити операції» відкриває саме ці операції. «Без категорії» не рахує перекази.

**Екран «Операції» (новий вигляд).** Угорі видно витрати й доходи за період, під ними фільтри одним дотиком. Переказ між своїми рахунками показано одним рядком. Дотик до операції відкриває вікно з усіма даними й діями: змінити, копіювати, повторити, видалити.

**Редактор операції (новий вигляд).** Тип вибирають трьома кнопками, валюту поруч із сумою, категорії плитками. Рахунок показано карткою в кольорі банку. Для переказу є «Звідки» і «Куди» з кнопкою, що міняє їх місцями.

**Картка балансу (новий вигляд).** Кругла кнопка перемикає власні кошти, кредитний ліміт і їхню суму. Смужка показує, з чого складається вибраний баланс. Око ховає суми лише на цій картці.

**Головна і Звіти (новий вигляд).** Блоки «Рахунки» й «Календар платежів» мають такий самий вигляд, як і їхні вікна. У витратах за рахунками стрілка показує, більше чи менше витрачено, ніж у минулому періоді. Старі блоки з попередніх дизайнів на новій Головній більше не показуються й не пропонуються: замість них відкривається новий блок із тими самими сумами, а решта є у Звітах і вікнах «Ще». У старих дизайнах нічого не змінилося.

**Розділити операцію (новий вигляд).** Одну покупку можна поділити між кількома категоріями: у вікні операції кнопка «Розділити». Решта лишається в головній категорії, залишок рахунку не змінюється. Звіти, ліміти, прогноз, пошук і експорт рахують кожну частину у своїй категорії. Якщо потім зменшити суму нижче за частини, застосунок попередить, що операція знову стане цілою.

**Редактор і «Ще» (новий вигляд).** Під рахунком є рядок «Часто» з двома рахунками, якими користуєшся найбільше. «Стан застосунку», «Якість даних», «Перевірка операцій» і «Діагностика» тепер одна сторінка «Перевірка даних» із чотирма вкладками. Закріплені раніше плитки відкривають свою вкладку.

**Швидкість і порядок.** Збереження великої бази швидше. Новий час платежу між 03:00 і 03:59 стає 04:00, бо цю годину навесні пропускають. Прибрано два екрани, які ніде не відкривалися.

# Виправлення помилкових оплат · 22.12.2026

Помилкову оплату підписки можна скасувати так само, як оплату боргу або розстрочки: повертаються попередня дата, історія й нагадування. Банківська операція залишається в обліку.

Якщо після оплати змінено дату або залишок, Finami їх не перезаписує. Натомість можна відв’язати саме списання: оплата, дата й залишок лишаються, а операцію знову можна змінити, видалити або прив’язати. Це працює і тоді, коли підписку, борг чи розстрочку вже видалено, і для оплат, записаних старішими версіями. Кнопка є в самій операції та в історії оплат.

Нова назва, сума або нагадування більше не заважають скасувати оплату й залишаються такими, як вибрала людина.

Виписку, операція з якої прив’язана до оплати, можна видалити після відв’язування. Повідомлення називає операцію й потрібну кнопку.

Якщо змінити дату платежу або підписки, нагадування зсувається на стільки ж днів. Перемикач біля дати дозволяє залишити його на місці.

Після відв’язування повернення від помилкової покупки повертаються його попередні тип і категорія. Категорію, вибрану пізніше вручну, Finami не змінює.

# Повтори й видалення виписок · 22.12.2026

Якщо за ті самі дні імпортовано інший файл того ж банку, Finami питає про повтор і на першому та останньому дні виписки, і коли в одному з файлів немає часу. Покупку, зроблену до або після днів виписки, повтором не вважає.

Гроші, які прийшли переказом зі свого рахунку й уже звірені, більше не записуються вдруге з іншого файлу того ж рахунку.

Однакові час, сума й опис на двох картках одного банку більше не блокуються. Рядок не вибрано, доки людина не підтвердить, що це окрема операція. Запис із тим самим номером банку, як і раніше, вдруге не імпортується.

Видалення виписки або скриншотів прибирає лише те, що підтверджували саме вони. Переказ, який є в іншій виписці, та операція, яку звірено з випискою, залишаються. Перед видаленням видно, скільки операцій буде видалено й скільки залишиться.

Якщо покупку не можна видалити через повернення, компенсацію або оплату, Finami називає цю операцію й пояснює, що зробити спочатку.

# Нова розстрочка, часткова оплата й підписки · 22.12.2026

Нова розстрочка більше не зберігається як повністю сплачена. Порожнє поле «Поточний залишок» означає, що ще нічого не сплачено, 0 — що розстрочку погашено. Уже збережені розстрочки Finami не змінює.

Частина щомісячної суми, записана в редакторі боргу або регулярного платежу, запам’ятовується: дата не переходить на наступний місяць, доки не сплачено решту.

Якщо підписку позначено сплаченою, а списання з’явилося через будь-яку кількість днів, Finami питає, чи це та сама оплата, і не закриває зайвий період. Відповідь «інша оплата» запам’ятовується для пізніших списань. Щотижнева підписка більше не питає про оплату минулого тижня.

Якщо розстрочку позначено сплаченою в іншому вікні під час перегляду виписки, імпорт не зараховує списання вдруге, а просить вибрати ще раз.

Якщо файл бази зник, але локальні копії залишилися, Finami більше не відкривається порожнім мовчки. Запис заблоковано, доки людина не вибере копію або порожню базу.

# «Лише позначити сплаченим» і справжнє списання · 22.12.2026

Якщо внесок боргу, регулярного платежу або розстрочки спершу позначено сплаченим, а потім з’явилося його списання, Finami питає «Це та сама оплата?». Відповідь «та сама» додає списання до позначеної оплати: борг, дата й нагадування не змінюються. Раніше те саме списання зараховувалося ще раз. Якщо позначених оплат кілька, показано їхні дати. Запитання обов’язкове, навіть коли оплату позначено давно. Після зміни суми, дати або рахунку відповідь треба вибрати ще раз. Запитання однакове у вікні оплати, редакторі операції та під час імпорту виписки.

# Прив’язка вже сплачених внесків

Якщо списання може входити до сплаченої суми, у вікні оплати можна додати його лише до історії або підтвердити новий платіж. Прив’язка до історії зберігає борг і дату, скасування прибирає лише зв’язок. Перейменування договору не скидає перевірку неврахованих в історії сум. Для «Я винен» повний плановий внесок у редакторі переносить дату за тим самим правилом, що й у вікні оплати.

# Одне списання закриває лише один платіж · 21.12.2026

Платіж, доданий у редакторі боргу, регулярного платежу або нової розстрочки з увімкненим «Також записати операцію», тепер одразу пов’язується зі своїм списанням. Раніше це списання пропонувалося ще раз і могло закрити наступний платіж. Зв’язок можна скасувати в «Історії оплат», списання залишиться.

Старі списання з редактора зв’язку не мають. Finami не змінює їх сама: перед прив’язкою просить підтвердити «Ця оплата ще не врахована».

Під час імпорту виписки списання за розстрочкою, яке вміщується в уже сплачену суму без записаних оплат, більше не вважається новим платежем автоматично. Картка питає, чи це новий платіж, чи вже врахований, і показує борг та дату для кожної відповіді. Межа 15 днів не змінилася. Варіант «уже враховано» тепер є й для сплаченої розстрочки та коли списання більше за залишок боргу. Кілька рядків однієї розстрочки не можуть зайняти один платіж двічі, перед записом відповідь перевіряється ще раз.

# Кнопка «Готово» над цифровою клавіатурою · 21.12.2026

Кнопка «Готово» не з’являлася на iOS 26: поле SwiftUI вже мало порожню панель, тому наша панель не додавалася. Тепер це штатна панель клавіатури на спільній сторінці `finamiPage()`, лише для цифрових клавіатур і лише на відкритій сторінці. Дотик поза полем закриває клавіатуру, як і раніше. У спливних вікнах лімітів бюджету панелі немає, там клавіатуру закривають «Зберегти» і «Скасувати». UI-тести перевіряють кнопку на звірці балансу й у редакторі очікуваного доходу.

# Перевірка конкурентного доступу до кешу · 21.12.2026

CaptureRegexCache використовує перевірювану відповідність Sendable. Словник скомпільованих виразів зберігається всередині блокування. Синхронний інтерфейс розпізнавання й налаштування мови для застосунку збережено. До регресійного набору додано компіляцію зі Swift 6 та перевірки паралельного доступу, повторного використання виразів і некоректних шаблонів.

# Перевірка підсумків звіту · 21.12.2026

У check-report-compare.sh витрати та повернення підсумовуються окремо як Int64. Це спрощує компіляцію тесту у Swift. Окрім загальної суми перевіряються обидві складові та знак повернення. Формули застосунку залишилися без змін.

# Тести звірки балансу · 21.12.2026

Тест клавіатури тепер завантажує тестову кредитну картку, яку обирає. Перед збереженням контрольного балансу тест чекає закриття клавіатури й перевіряє введену суму. Перевірки кнопки «Застосувати» й залишків після перезапуску збережено. Логіка обліку не змінювалася.

# Спільна тема для редактора блоків і форм · 21.12.2026

Редактор «Блоки головної» використовує FinamiList зі збереженням перетягування та індивідуальних фонів блоків. Редактор, операції категорії, введення суми та вибір дати й часу отримують спільне оформлення сторінок через finamiPage(). Перевірку теми в check-build124.sh збережено.

# Суперечливий знак поповнення · 21.12.2026

Відновлено відхилення неоднозначного повідомлення «Поповнення -100 грн» без окремих ознак банківської операції. За наявності маски картки, балансу або часу таке повідомлення потребує вибору напряму у «Вхідних». Додано тести для обох варіантів написання мінуса. Початкову перевірку в `Tests/main.swift` збережено.

# Покупка у двох валютах · 21.12.2026

Коли банк показує дві суми в гривнях і доларах, одну в дужках, Finami залишає покупку у «Вхідних». Наприклад, для «Оплата 412,30 UAH (10,00 USD)» користувач бачить обидві суми й вводить фактичне списання у валюті рахунку. Finami не обирає суму та не обчислює курс із цієї пари автоматично.

Підказка містить лише відформатовані числа й коди валют. Перевірки охоплюють обидва порядки валют, повторне читання черги, зайву третю суму, відхилену оплату та відсутність автозапису в журналі.

# Банківські повідомлення й Wallet · 21.12.2026

Продовження локальної роботи від `8aa1efa` у гілці `codex/finami-capture-review`.

- Додано незавершені тести до змін Клода для коротких масок, знака поруч із валютою, кешбеку й підписаних сум Wallet.
- Розпізнавання маски та перевірка перед автозаписом використовують спільне правило. Цифри після «4…» і «4x» більше не приєднуються до суми. Неоднозначні межі з пробілом потребують підтвердження.
- Суперечність між напрямом і знаком потребує перевірки, зокрема у «Оплата+ 100 грн» і «Зарахування -100 грн». Для Wallet знак оригінальної суми у валюті зберігається в підказці після відкриття черги.
- Версія правил черги підвищена до 110. Події попередньої версії залишаються для перевірки. Раніше збережені операції та банківські виписки не переписуються.
- Додано перевірки 288 комбінацій масок, черги, підказки в EUR і відсутності автоматичних списань на рівні моделі журналу.

# Bank messages: three more after ChatGPT's check of 3b30830 · 2026-12-21

Branch `finami-merge-look`, on `2b0b56c`. ChatGPT's `ДЛЯ-Claude-перевірка-3b30830.md`; Claude reproduced all three before changing anything.

- **A card mask with a space joined the amount.** «Оплата картка * 123 100 грн» was posted automatically as 123 100 грн (also «•••• 12», «x 123»). A mask with its 1–4 digits is now cut out before money is read; when such a mask stands right before the amount, the payment waits for a person. A plain «123 100 грн», a full «*1234» and an ellipsis are unchanged.
- **A sign against the words.** «Оплата + 100 грн» was posted as a purchase. A plus beside a purchase, or a loose minus beside a credit, now asks for the direction, and an automatic purchase needs a known direction.
- **Wallet «Сума:» with a sign.** «Сума: +125,50 ₴» and «Amount: -125.50 UAH» now ask for the direction too, and «+ 125 ₴» keeps its plus in the hint. When a credit is chosen, Вхідні say «Сума зарахування» and show no possible duplicate purchase.
- **Checks.** `check-build107-capture` 127; `check-preview102` 21, `check-preview103` 17, `check-build135` 65, `check-build108-capture` 76 on a «Europe/Kiev» copy.

# Bank messages and Вхідні: seven fixes after ChatGPT's automation check · 2026-12-21

Branch `finami-merge-look`, on `fc732d9`. ChatGPT's `Перевірка-автоматизації-c946b99.md` (A1–A7); Claude checked each against the source and all seven held.

- **A1. A shop named like a bank.** The bank is read without the merchant field (and without the PUMB shop line), so «Магазин: Приват Маркет» is not PrivatBank. When the message names another bank than the one set in Shortcuts, the payment is no longer dropped: it waits in Вхідні for a person to pick the account.
- **A2. A fee, cashback or bonus is never the purchase.** When a purchase names only such an amount, Вхідні ask for the purchase amount; a foreign purchase amount is shown as the hint. «Оплата комісії 5 грн» still pays the fee itself, and a cashback credit stays a credit.
- **A3. Card masks.** «x123», «ХХХХ12» and the like never join the amount; two or three digits pick no account.
- **A4. A signed Wallet amount.** «+125,50 ₴» keeps its sign in the hint and asks for the direction instead of guessing a purchase.
- **A5. Another account currency.** A typed amount is cleared when an account in another currency is chosen in Вхідні.
- **A6. Linking keeps the card choice.** «Пов’язати без нового списання» binds the Apple Pay card when the switch is on, never over an existing binding (`FinamiCaptureBatch.bindWallet`).
- **A7. Typed amounts are never rounded.** `finamiTypedMinor`: at most two decimals and spaces only between thousands, for Вхідні, the installment field and the number pad. Statements and rates keep `bankMinor`.
- **Checks.** `check-build107-capture` 115, `check-build135` 65, `check-build108-capture` 76, `check-preview103` 17 — the last three on a copy with «Europe/Kiev», because Foundation on Windows stops on «Europe/Kyiv» (the same on the code before this change).

# Payments: three more after ChatGPT's check of the nine · 2026-12-21

Branch `finami-merge-look`, on `bf6da2f`. ChatGPT checked the nine fixes (`Перевірка-Claude-bf6da2f.md`) and found three more places; Claude checked them against the source and all three held.

- **A later date still opened the earliest one.** The missed payments above the calendar grid, the planned rows of «До сплати» and the list «Що оплатити» opened the payment from any of its dates, so a second missed date showed the first one. Now, as with the pay button, only the earliest unpaid date opens it (`FinamiDuePayment.isFirstUnpaid`); a later date is a plain row without the arrow.
- **The classic editor showed a hidden sum.** With the «original» editor style, the amount field held the saved sum even when amounts were hidden; the new path from a paid calendar date led there. Now the field shows «••••» and a new sum is typed on the number pad, as in the other styles; the custom keys stay off a hidden sum.
- **A far bank schedule.** `FinamiPayment.lastDate` cut a confirmed schedule to 60 years; it now takes the schedule's own last date.
- **Checks.** `check-look` 126, `check-build127` 23; the rest unchanged.

# Payments and Звіти: nine fixes after ChatGPT's check · 2026-12-21

Branch `finami-merge-look`, on `c946b99`. ChatGPT checked the functions behind the new look (`Додаткова-перевірка-c946b99.md`); Claude checked each finding against the source, all nine held, and the owner approved the fixes. Nothing new is stored; the ledger, storage and money rules are unchanged.

- **Календар opened another payment date.** A paid date and a forecast found their payment by id (`upcomingPayments.first`), which is always the earliest unpaid date, so its details showed another date and sum. Now, as in the old calendar, only the earliest unpaid date opens the payment; a paid date opens the operation that paid it (`FinamiCalendarEvent.operationID`, from the paid record), a forecast opens nothing.
- **The debt in the payment form stayed visible.** «Достроково» or «Підставити всю суму боргу» put the whole remainder in the field; choosing an account with hidden amounts afterwards left it readable. Now a remainder the app filled in (`filledAmount`) is shown as «•••• · уся сума боргу» while amounts are hidden, with «Ввести суму вручну». An amount the person typed stays as typed, and the field is never emptied by itself, since an empty field means the planned payment.
- **Звіти: the order gave hidden sums away.** With hidden amounts the account and category rows were still ranked by sum. Now they keep the accounts' own order and the categories go by name, inside a group too (`finamiBreakdown(masked:fixed:)`), so the order and the «Топ» say nothing about them.
- **Звіти: refunds disappeared from the breakdown.** Rows with more refunds than spending were dropped, and with only refunds the list was empty. They now follow under «Повернень більше, ніж витрат · не входять у відсотки» as negative sums, without a share or a bar, so the rows add up to the net total.
- **Розстрочки: the last date.** The card counted whole months from the next date and missed a partly paid payment and the agreed day (29–31). It now takes the last date from the calendar's own dates (`FinamiPayment.lastDate`); a bank schedule keeps the bank's last date. `finamiLastPaymentDate` is removed.
- **Розстрочки: «2/3» when paid off.** `finamiPaymentCount` counts every payment done once the contract is paid in full, and the ring shows a tick and «Погашено». The earlier homes and the import use the same count.
- **Звіти: the daily average.** A payment already written for a later date was spread over the days passed. While the period runs, only what was spent in those days is spread (`FinamiReportInsights`); the old Звіти use the same figure.
- **Звіти: «До поточного періоду».** It vanished one step ahead, because the next period starts where the current one ends. `finamiIsCurrentPeriod` compares half-open.
- **Звіти: changing «Від».** The handler read the end after writing the start, got this month instead and left the pair inverted. Now it reads the end first and compares calendar days (`finamiCustomRange`, `finamiCustomEnd`).
- **Not done here.** ChatGPT's ideas (an installment's own «Ще сплатити цього місяця», expanding all missed payments in the calendar) wait for the owner. Its note on bank messages (`Перевірка-автоматизації-c946b99.md`, A1–A7) was checked: all seven hold; they are a separate change.
- **Checks.** `check-look` 124, `check-report-compare` 23, `check-build127` 21 and the rest unchanged; whole-app type check unchanged against the stand-ins. Xcode, the simulator, UI tests and a device were not run.

# The merge, after ChatGPT's review: six fixes · 2026-12-21

Branch `finami-merge-look`, on `29d3ff0`. ChatGPT reviewed the merge (`Огляд-Claude-29d3ff0.md`); Claude checked each finding against the source, all six held, and the owner approved the fixes. The ledger, storage and money rules are unchanged.

- **«Без категорії» opened an empty list.** A purchase captured from Apple Pay or a bank message and saved without a category is counted there (`needsCaptureAttention`) but is not a review case (`requiresReview`), and the list kept only review cases. The rule is now one pure function, `finamiReviewEntries` (`FinamiReportCore.swift`); `FinamiReportReviewList(uncategorized: true)` also shows such purchases. Every other caller keeps its list.
- **The small «Потребує уваги» block.** It counted missed payments but «Переглянути все» opened only the inbox. Now `FinamiLookAttention.compactRows`: operations open the inbox, missed payments the calendar, both rows when there are both.
- **Folding.** A block the new look borrows from the earlier homes (`FinamiConceptDashboard(collapsible: false)`) is drawn open and its title folds nothing, so folding on one home no longer changes the other. Hidden amounts stay shared on purpose. After ChatGPT's second review the same switch reaches `DashboardTile(collapsible:)`, which draws the ten kinds the borrowed dashboard hands on (Цілі, Борги, the credit blocks, the payment calendar, the forecast and others): open, no folding title, no «Згорнути блок» on a long press.
- **«Змінити головну» on the earlier Studio homes.** Taken from ChatGPT's stage 4: the forecast, the review and the facts-card budget get a minus in «Інші блоки», and the facts card does nothing while the home is being edited.
- **The theme in «Дизайн».** The preview and ChatGPT's swatches use the theme the app will use (`finamiAppliedDark`, `FinamiDesign.appliedScheme`, also used by `IzanamiShell`): a night style in the light theme is previewed light. Known limit: with «як у стилі» and a dark style chosen, the preview of a light style follows the current theme rather than the phone's.
- **Звіти.** A period where refunds outweigh spending says «повернення перевищили витрати» instead of «лише повернення».
- **Checks.** `check-look` 106, `check-report-compare` 13, `check-home-redesign` 50, `check-studio-hidden-blocks` 29 and the rest unchanged; whole-app type check unchanged against the stand-ins. Xcode, the simulator, UI tests and a device were not run.

# The new look, merged: ChatGPT's four skins, its journal and the block order · 2026-12-21

Branch `finami-merge-look`, from `finami-design-fixes` (`c062f91`). The owner decided that Claude merges and ChatGPT reviews, and that Claude writes ChatGPT's four styles from ChatGPT's mock-up v9 (`Finami-ChatGPT-Review-v9.html`) instead of merging ChatGPT's stage-4 colour code, which reused the eight earlier keys. The ledger, storage and money rules are unchanged. The eight earlier styles keep their keys, colours and homes, as the way back.

- **ChatGPT's four skins.** New keys `Finami GPT Accent`, `Finami GPT Premium`, `Finami GPT Hybrid`, `Finami GPT Night` (`FinamiDesign.gptLooks`, `FinamiDesignPolicy.gptLooks`), all in `readyLooks`. Colours from the mock-up's CSS in `FinamiStudioTokens` (the widget uses them too); ChatGPT's night is Orbit's palette, as in its mock-up. `FinamiLookSkin` gains four flat skins: cards, rows and buttons come from the palette, the corner radius is the mock-up's (19/25/18/24), Premium has the accent glow at the top and a soft balance card, Hybrid two glows and see-through cards. Every text pair keeps 4.5:1 in both themes (tested).
- **«Дизайн».** Two rows, «Claude» then «ChatGPT»; the name under a swatch is short, the full name is «Акцент · ChatGPT» and so on. Choosing a ChatGPT skin goes through the same `chooseLook`, so font, accent, layout, theme, hidden amounts and the simple home stay.
- **From ChatGPT's code, reviewed and taken as is.** `FinamiOperations.swift`: the filter button beside the search, «…» opens the details of a record (copy, repeat on a date), the amount opens a number pad with a draft and «Скасувати», a date sheet with «Вчора/Сьогодні/Зараз», recent categories by date, the removal note shows balances only when nothing is hidden. Studio styles without a chosen editor style now open the «bankingPro» editor. `FinamiDesignKeyboard`: no more than two digits after the comma.
- **Block order (ChatGPT's stage 2, Д1–Д2).** Once the person has arranged the blocks (`db.dashboard`), the earlier Studio homes draw them in that order (`DashboardItem.studioOrder`, `studioFactsAnchor`); without a saved order the first-launch composition stays. A single shared tile keeps the privacy of its whole group (`FinamiConceptDashboard.paymentMaskScope`). ChatGPT's repainting of the earlier homes was not taken.
- **Not taken from ChatGPT's stage 4.** Its style chooser on the eight earlier keys, `FinamiAccentHome` palettes and repainted Studio homes, the classic Звіти, Календар and «Ще» changes. They stay in ChatGPT's folder and archives; the owner can ask for any of them separately.
- **Checks.** `check-look` 98 (21 new for ChatGPT's skins), `check-studio-hidden-blocks` 28 (ChatGPT's 7 for the block order), `check-home-redesign` 48 (number pad and removal note), `check-build132` 224 (ChatGPT's Operations line). Run on Windows; Xcode, the simulator, UI tests and a device were not run.

# The new look, Claude's part: «Акцент» and «Нічний» · 2026-12-21

Branch `finami-design-fixes`, from `finami-csv-report-fixes` (`3466132`). The owner asked Claude to code its own approved mock-ups (Головна, «Ще» and its windows, Календар, Звіти, «Дизайн») while ChatGPT codes Операції, the new operation, Premium and Hybrid; the two parts are merged later. Nothing here changes the ledger, storage, money rules or the eight Studio styles.

- **Choosing it.** `FinamiDesignPolicy.looks` names four skins of one structure: Finami Accent, Finami Premium, Finami Hybrid, Finami Night. Only `readyLooks` (Accent, Night) can be chosen; a stored Premium or Hybrid opens Accent until its colours exist. Colours live in `FinamiStudioTokens` (the widget uses them too) and `FinamiLook` (`FinamiLookParts.swift`). The eight Studio styles stay as they are and stay the way back until the merge.
- **Routing.** Only where a look is chosen: `FinamiSignatureHome` → `FinamiLookHome`, `More` → `FinamiLookMenu`, `Reports` → `FinamiLookReports` (the old page is `classic`, unchanged), the dock gets the look's surface. «Новий дизайн» at the top of «Вигляд» opens `FinamiLookGallery`.
- **Saved home blocks.** `AppearancePreferences` reads `homeBlocks` and the new `look*` fields through `FinamiStoredBlock`: an unknown or misspelled block name is skipped instead of making the whole base unreadable. New optional fields only, at the end.
- **Pages.** Головна with its editor (28 blocks, order, sizes); «Ще» with search, «Мої», groups, pinning and hiding; Підписки, Розстрочки, Борги, Цілі, Бюджети, Рахунки and the payment calendar as windows over the existing editors and commands (`saveSubscription`, `saveAccount` with the edit guard, `FinamiPaymentCheckout`, `restoreInstallment`, `purgeInstallment`); Звіти with the same stored period, account and comparison setting as the old page; «Дизайн» with a live preview of the person's own home. Amounts follow the same masking (`privateAmounts`, `paymentMasked`, `accountMasked`, `aggregatesMasked`); counts stay visible.
- **`FinamiPaymentCheckout`.** New `early` (default false): «Достроково» prefills the remaining installment sum, never when the payment is hidden. Every other caller is unchanged.
- **Tests removed (owner's decision).** Five UI tests of the old design screens; the four of today's eight styles stay until the merge. `ci-ui-shards.py`: 66 tests in 4 parts.
- **Fixes after ChatGPT's review (2026-12-21).** Each finding was checked against the source first.
  - *Budget limits while amounts are hidden.* «Бюджети й ліміти» opened the field with the hidden limit in it, and an empty field removed the limit. Now the field opens empty while amounts are hidden; left empty it keeps the limit, and «0» removes it (`finamiLimitInput`). The classic `Budgets` page from the base is unchanged.
  - *«Що оплатити» and the block's eye.* The list, the payment details and the checkout opened from a hidden block now hide the same sums (`\.finamiMask`).
  - *An incomplete schedule.* The «Що оплатити» window says the schedule could not be calculated instead of «До кінця місяця платежів немає».
  - *Choosing a skin.* The gallery no longer applies the style blueprint: `AppearancePreferences.chooseLook` changes the skin only, so font, accent, layout, the simple home, theme, hidden amounts and charts stay.
  - *Refunds in the day chart.* A day with more refunds than spending goes below a zero line instead of showing nothing (`finamiSignedBars`). Totals and the ledger are unchanged.
  - *«Найбільше змінилось».* Categories are compared over the same days as the totals: `FinamiReportInsights.currentCategories`, so a later date of this month does not count yet when «ті самі дні» is on.
  - *Home block sizes.* The size of a block of a newer version is kept when the home is saved again.
  - The classic `Reports` page has the same chart and category issues; they are left to its owner (ChatGPT), with these helpers available.
- **Checks.** New `Tests/check-look.sh` (77), `Tests/check-home-blocks-compat.sh` (12) and `Tests/check-report-compare.sh` (6), all in `run-regression.sh`; `check-build132` expects the ready looks among the selectable styles. Run on Windows: check-look 77, check-report-compare 6, check-home-blocks-compat 12, build131 53, build132 172, home-redesign 47, studio-hidden-blocks 21, architecture-guards 4, report-chart 12, export-report 20, check-61 24, check-62 36, build126 2, `ci-ui-shards.py --check`, `ci-source-manifest.py`. A type check of the whole app against Windows stand-ins gives the same 162 known stand-in errors as before the change and no new one. Not run: Xcode, the simulator, UI tests, screenshots, an iPhone.

# CSV amounts open in a Ukrainian Excel, and the spending strip shows long periods · 2026-12-20

Branch `finami-csv-report-fixes`, from `finami-keyboard-close` (`4db0098`). Found by Claude in the full check of 2026-12-20, both fixes approved by the owner.

- **CSV, what happened.** Both exports («Експорт звітів» and the journal in «Налаштування») separated columns with «;» but wrote numbers with a point. Excel 16 with Ukrainian settings read 12.05 as 12 May and 125.50 as text, so a sum of the column was wrong.
- **CSV, now.** `finamiCSVNumber` writes plain numbers with a decimal comma: amounts, fees, original amounts and the exchange rate. Anything else stays quoted text protected from formulas. The .xlsx, PDF and calendar exports, the column order and the hiding of amounts are unchanged. A program that expects a point in this CSV needs the comma now.
- **Strip, what happened.** A custom period over 62 days is drawn by month. The charts looked for sums under the day the period starts (15 September, 15 October…), while the report keeps them under the first day of the month, so the strip said «Витрат немає» next to a correct total. Only the first 62 months were drawn.
- **Strip, now.** `FinamiReportSnapshot.chartKeys` gives the steps under the same keys as the sums, for both `dayStrip` and `spendingBars`. Every month of the longest period (ten years) is drawn. Totals and other periods are unchanged.
- **Checks.** `Tests/check-report-chart.sh` (new, in `run-regression.sh`) and new cases in `Tests/check-export-report.sh`. A sample file of the report export, with invented data, opened in Excel 16 with Ukrainian settings: every amount, fee, original amount and rate is a number, and the sums are right. The screens are not compiled in Xcode and not checked on a simulator or a device.

# The keyboard closes with a tap outside the field or «Готово» · 2026-12-17

Branch `finami-keyboard-close`, from `main` (`959f3dc`). Reported by the owner on «Звірити баланс», fix approved by the owner.

- **What happened.** A number pad has no key that closes it, and Finami's pages had no other way: no tap outside the field, no «Готово», no swipe (only «Рух грошей» closed it by scrolling). The keyboard stayed over «Різниця» and «Зберегти контрольний баланс».
- **Now.** `FinamiKeyboardDismiss.swift` (new), installed once in `Root`. A tap outside the field being edited closes the keyboard, on every page and in sheets. The tap still reaches the button or row under it (`cancelsTouchesInView = false`) and does not block scrolling. A tap in a text field, or in the row of the edited field (its title, its clear button), keeps the keyboard. A button that moves the focus to another field keeps that field's keyboard. Number, decimal and phone pads get a «Готово» bar above the keys, unless the screen already has its own bar. Typed text is never changed.
- **Not changed.** Ledger, storage, privacy, the lock and the reconciliation itself.
- **Checks.** `Tests/check-keyboard-dismiss.sh` (new, in `run-regression.sh`): source checks of the rules above and `swiftc -parse` of the new file and the UI test file. `ci-ui-shards.py --check`: 71 UI tests in 4 parts. New UI test `testNumberPadKeyboardCloses`: types into «Використано кредиту», taps the title, then uses «Готово», and checks that the amount stays. Not compiled in Xcode, not run on a simulator or a device yet.

# The separate-purchase UI test waits for a slow simulator · 2026-12-16

Build 137 (`b27f045`) failed only in UI part 4: `testSeparateManualPurchase` failed twice, at two different steps, on a runner that took about 100 minutes for a part the others ran in 40. In the first run the second operation came later than 15 s after «Зберегти як окрему витрату»; in the retry the long press showed no «Повторити операцію» within 15 s. The same test passed in part 4 of build 136 on `95755d6`, and the code it checks has not changed since.

- **`UITests/FinamiUITests.swift`, `testSeparateManualPurchase`.** The steps and the checks are the same. The row must be tappable before the long press (1.5 s instead of 1.1 s), and the menu has 20 s. If it does not appear, the test saves a screenshot, relaunches the app with the same data and presses again, at most three times. The editor and «Зберегти як окрему витрату» have 30 s; the two operations, after saving and after reopening, have 60 s through the new `waitForOperationRows`, which says what was on screen when it fails.
- **Not changed.** The app, the other tests, the retry rule.
- **Checks.** `swiftc -parse` of the UI test file, `Tests/ci-ui-shards.py --check` (70 tests in 4 parts), `check-build126`, `127`, `131` and `132`. The UI test itself runs only on a Mac.

# «Заплановано» hides the sum of a hidden planned operation · 2026-12-16

Branch `finami-three-fixes`, from `gpt-ui-134` (`95755d6`). Found by ChatGPT (16.12), checked by Claude, approved by the owner.

- **What happened.** A visible account with a planned transfer to or from a hidden account showed «Заплановано: 1 · −500,00 ₴», while the history hid that transfer. The same held for a planned payment of a hidden subscription. `plannedText` masked the sum only by the account's own privacy.
- **Now.** `FinamiPlanned` keeps its operations, and `plannedText` also asks `FinamiPrivacyPolicy.masksPlanned`: the sum is «••••» when any planned operation is hidden, both on the account card and in «Власні кошти». The count stays. The check uses today's privacy and is never cached with the sum. Rule 9 (a visible account shows its balance) is unchanged.
- **Checks.** `Tests/check-planned-privacy.sh` (new, in `run-regression.sh`): seven cases of the policy and a source check of the Store line. Not compiled in Xcode, not checked on a simulator or a device.

# A payment marked as paid waits for its debit · 2026-12-16

Branch `finami-three-fixes`. Found by ChatGPT (16.12), checked by Claude, approved by the owner.

- **What happened.** «Лише позначити сплаченим» for a subscription, then «Вже є в операціях» for the same debit: the debit closed a second period. The history showed two payments for one debit, the next date and the reminders moved a month too far. The ledger itself was right. `finamiConfirmPayment` skips the similar-payment check for an existing debit, and `finamiUnlinkedPayments` did not offer the marked payment, because its record already existed.
- **Now.** A record without an operation no longer explains its history entry, so a marked payment is offered like an entry written by hand: «… вже записано оплату. Це та сама оплата?» — in the payment sheet, the operation editor and the statement import. «Та сама» gives the debit (an existing one or a new one) to the record that was marked: the same record, the same period, the next date and the reminders stay. «Інша» closes one more period, as before. Older marked records with another identifier are found by date, amount and currency.
- **The switch «Це інша, окрема оплата».** It listed the marked payment too, so the payment could only be confirmed after calling it different, and then the question asked whether it was the same (ChatGPT, review of 16.12). `finamiAskedMarkedRecords` leaves records that the question covers out of the switch, in the sheet (`similar`), in the operation editor's «Це окрема нова оплата» (`similarPayments`, ChatGPT, 16.12) and in `finamiConfirmPayment` alike. A payment that already has its debit still needs the switch.
- **Checks.** `Tests/check-subscription-link.sh`: 58 PASS, with a source check that both switches use the same rule (was 38), including a debit two weeks before the form's date with a 30-day search (the question uses the debit's date) and the state after the file is read again. The new cases fail on the old code. One older expectation changed on purpose: after «Лише позначити сплаченим» with «Це інша оплата», the new marked payment also waits for its debit.
- **Open.** Contracts (installments) have the same order of steps without any question; this change covers subscriptions only.

# The first UI run is read by the log and by Xcode together · 2026-12-16

Branch `finami-three-fixes`. Proposed by Claude, agreed with ChatGPT (16.12), approved by the owner.

- **What happened.** Build `49643571058`, part 1: the log said `testAppearanceSheetsSelectionAndPersistence` passed while xcresult had its time-out; `testB131GlassAndInk` failed while the app was closed and was logged again as passed. `attempt()` stopped on «Contradictory result», so three doubtful tests were not run again, and the reason went to the log only.
- **Now.** The UI job also saves `xcresulttool get test-results tests` as `test-summary-tests.json`. A first-run test counts as passed only when the log says «passed» once, nothing names it failed or stopped by its time allowance, and Xcode says Passed. Every other started test is doubtful and runs again (at most five, as before); unfinished ones are owed as before. The retry stays strict: a time-out in its log is a failure even when «passed» follows, and Xcode must name exactly the same tests, each once, with the same results (ChatGPT, review of 16.12: an extra or a repeated name and a late «passed» were accepted). Without per-test results any disagreement still stops the part, also when the counts happen to agree (ChatGPT, 16.12: numbers alone never decide which tests passed). Disagreements are a warning, a refused `plan` or `part` is an error annotation with its reason.
- **Changed on purpose.** With Xcode's per-test results, the 15.12 case (log passed, xcresult failed) no longer stops the part: the test runs again and must pass cleanly. Without them it stops as before, now with its reason.
- **Checks.** `Tests/ci-ui-results.test.js`: build 136 with all 18 names of part 1 (15 counted, 3 run again), the refusals ChatGPT listed (two of three pass, one missing, an extra one, a duplicate, a skip, a contradiction, a duplicate in the plan), the same case without per-test results, a disagreeing retry, more than five doubtful tests and the annotations. The new cases fail on the old script. The shape of the per-test JSON is not proven on a Mac: an unknown shape counts as no per-test results.
- **Not changed.** The time estimate of a retry (five minutes a test) — ChatGPT noted it is too low for long tests; the retry is still bounded by the job's deadline.

# Verify the complete cash trial input and focus icon search · 2026-12-15

Branch `gpt-ui-134`, following `80054f9`. ChatGPT, pending Claude review.

- Build 135, UI 4/4. The recording showed only 9 in the purchase field after typing 9000000. Verify the first digit after the date picker appears, enter the remaining digits and verify the full value before leaving the field. The retry reported the expected shortage after its predicate had already timed out. Read the result by static text identifier and evaluate each returned label before checking the deadline. A sufficient-funds result still fails. Preserve the relaunch check across all element types.
- Use focus-aware input for the category icon search and verify the entered term. The retry stalled at app startup, before the search. PID 93430 was sampled during UIKit menu construction. The diagnostic file eventually appeared despite the warning. The retry had two failures before the monitor interrupted xcodebuild.
- Swift syntax, 15 simulated checks and the assignment of all 70 UI tests passed locally. No changes to financial calculations or CI gates. The startup stall and integration on iOS still need validation.

# Stabilize search input and reduce redundant appearance queries · 2026-12-15

Branch `gpt-ui-134`, based on `117326f`. ChatGPT, awaiting review by Claude.

- Build 135, UI 1/4. The search field lost keyboard focus before XCTest typed "balance". Use the existing focus-aware input helper, verify the actual query before navigation and target the two buttons by identifier. This also prevents the unfiltered reconciliation link from producing a false pass.
- The retry selected blue successfully. XCTest then reported a busy main thread during the Mode sheet transition. After selecting or cancelling, only scroll to read the value if the row is missing. Keep the viewport checks before every tap, all four selections, cancellation and persistence after relaunch. This reduces query load. The source of the stall remains unconfirmed.
- Local checks passed for Swift syntax, eight simulated input and value cases, the UI gate, stall diagnostics and the original assignment of all 70 tests. Xcode and simulator verification pending. No changes to the app, financial logic or release checks.

# UI tests for the design panel and slow OCR · 2026-12-15

Branch `gpt-ui-134`, based on `finami-inbox-newest-first` at `90192d0`. ChatGPT, pending Claude review.

- Build 134, UI 1/4. The tap at (201, 702) reached the pinned restore button covering the Accent row. Limit the design form's usable area using the current restore, apply or undo action. The sheet and other screens retain their previous bounds. The retry timed out during launch, which remains a separate issue.
- Build 133, UI 3/4. Both PUMB captures showed active recognition. After 60 seconds, allow up to 150 seconds total only while the processing indicator exists. Keep early success and error exits and all amount checks.
- Updated the source manifest. No app, ledger or workflow changes. Swift syntax, local geometry and simulated timing checks passed. Xcode and simulator validation pending a manual run.

# Stall samples no longer compete with the tests they watch · 2026-12-15

Branch `finami-inbox-newest-first`, separate commit. Build `49542916488`, part 3.

- **What happened.** `testPumbZeroNextPaymentOCR` failed in the first run and in the retry, `testRealVisionOCRPopulatesInstallmentFields` in the first run: «OCR did not expose a tappable result». Every UI query in their wait took 23-60 s. The same three tests, in the same part, passed in build `49484861597`; the app code differs only in the inbox. The only change that reaches these tests is the stall sampling, which sampled part 3 eight times during such waits (3 s at 1 ms each, then symbolication).
- **Lighter and rarer.** A sample is now taken after 50 s of silence instead of 25 (XCTest stops waiting for an idle app at 60 s), for 1 s at 10 ms instead of 3 s at 1 ms, at `nice -n 15`, at most 3 times a run and 5 minutes apart instead of 6 and 90 s. Fake run: a 32-second pause is no longer sampled, a 58-second pause once.
- **Not proven.** A slow machine could explain it as well; the screenshots of the failed OCR screens (`ocr-pumb-zero-review-missing`) are in the run's artifacts and have not been looked at yet. The test's 60-second wait is unchanged until they are.

# A dead simulator no longer blocks the retry · 2026-12-15

Branch `finami-inbox-newest-first`, separate commit. Found in build `49542916488`, part 1.

- **What happened.** After 4 of 18 tests (2 passed, 2 failed; the fifth xcresult entry was the runner) the simulator stopped answering: a screenshot timed out (`testB131GlassAndInk`), the next launch hung for its 20 minutes (`testB131StudioHomes`), then «Timed out trying to boot simulator». The stall sample shows the app's main thread waiting for the simulator's render server (`CA::Render … mach_msg`), not in Finami code. xcresult counted the test runner's own error («FinamiUITests-Runner (…) encountered an error») as a third failed test.
- **The retry now runs.** `Tests/ci-ui-results.js` (`attempt`) refused that entry as an invalid test name, so `plan` stopped and the 2 failed and 14 unfinished tests were never run again. The runner error is now recognised by its exact form, is not a test and does not count towards the five-failure limit; the failed and unfinished tests run again on a restarted simulator, with a warning that the runner failed. The xcresult count must still add up, any other unknown name is still refused, and a runner error during the retry is not a pass.
- **A restart that does not boot is not used.** `restart_simulator` ignored a failed `bootstatus` and returned success, so the retry would have run on a dead device (ChatGPT, 15.12). A failed boot is now tried once more after restarting the CoreSimulator service; if that fails too, it says so and returns 1, and no retry is started (the part stays red). Both callers check it. Checked with a fake run: booted at once, booted on the second try, never booted.
- **Export cannot fail a part.** «Export test reports and attachments» waited 10 minutes on `simctl` of the dead simulator and failed the job. Its simulator calls are now bounded (60 / 120 s, `perl alarm`) and the step is `continue-on-error`: it only collects diagnostics; the part is decided before it by `node Tests/ci-ui-results.js part`.
- **Check.** `Tests/ci-ui-results.test.js`: the case of this build (unit and command level), a count that does not add up, an unknown «encountered an error» name, a runner error during the retry.

# The inbox event that arrived last is at the top · 2026-12-15

Branch `finami-inbox-newest-first`. It contains `finami-subscription-payment` up to `e7b65c7`, which is the base of its patch archive (six files); applied to an older state, the patch leaves the older `Tests/ci-stall-sample.py` and the manifest does not match. Asked by the owner. Not compiled in Xcode yet.

- **«Вхідні операції → Нові події»: the event that arrived last is first.** The list used to follow the date of the payment itself, so a message about a morning payment that came in later ended up at the bottom. Each event now records when it reached Finami (`CapturedPayment.receivedAt`, set when the event is made; the queue stores and returns it unchanged). An event already waiting from an older build takes the time of its queue file; the file is not changed. With no time at all, the payment date is used. Equal times: the later payment first, then a fixed order by id.
- **Processing is unchanged.** The queue is still read and saved oldest payment first; only the screen (`FinamiReportReviewList.filteredEvents`) uses the new order. The date shown in each row is still the payment date.
- **Check.** `Tests/check-inbox-order.sh` (14 checks, in the regression run: a late message, reopening, an old event, equal times; on the Mac 3 more with a real bank text that carries its own payment date). It fails if the list is ordered by payment date again.

# A subscription payment is never counted twice · 2026-12-14

Branch `finami-subscription-payment` from `gpt-ci-04` (`c80a458`). Not compiled in Xcode yet. Found by ChatGPT, reproduced by Claude with the real commands.

**Problem.** «Записати оплату» in a subscription moves its next date but makes no recorded payment. When the same payment was then linked to its debit, created as a debit or marked as paid, the date moved once more: 14 December → 14 January → 14 February.

- **One question before saving.** «14 груд. вже записано оплату 199 грн. Це та сама оплата?» «Та сама» only links the debit: the next date, the reminders and the history stay. «Інша» closes one more period and shows the new date first. «Скасувати» changes nothing. With several such payments the person chooses one. Hidden amounts stay `••••`.
- **Everywhere.** The check is in `finamiConfirmPayment`, so the payment screen, the operation editor and the statement import use the same rule, and nothing can be saved without an answer.
- **No change of the file format.** A new recorded payment and its entry in the history share the identifier. Older links are recognized by date, amount and currency and are not rewritten.
- **Dates that have already moved twice are not corrected automatically.** The next date can be changed in the subscription.
- **Statement import tells the truth.** «Оплату зараховано» appears only after the save has succeeded; a refused link says so and the imported operation stays. The same for installments. A row without an answer is imported as an ordinary expense and the summary says that the payment is waiting.
- **Privacy.** An entry linked to a debit of a hidden account is masked also when its day differs from the day of the debit.
- **Tests.** New `Tests/check-subscription-link.sh` (37 checks), two checks of the import summary and one UI test (70 in total).

# One simulator build for the four UI parts, 69 UI tests · 2026-12-14

Written by ChatGPT (archive `Finora-04`), reviewed and completed by Claude on the branch `gpt-ci-04`. Not built yet; the time saved is not measured.

**ChatGPT**

- **One build.** The job `prepare` compiles the app and the tests once. The four UI parts download that build and check its SHA-256, commit, Xcode version and architecture before they start.
- **Release gate.** `Tests/ci-ui-results.js` compares the tests by name with the plan and with the source, not only by number. The IPA still waits for all UI parts and the regression.
- **Pushes.** The regression runs once per push. Quick Compile does only source checks on a push; pull requests and manual runs still compile.
- **UI tests: 58 → 69.** The long design matrix and the Studio homes are split into shorter tests with the same checks. New: link an Apple Pay event to a saved expense, save a repeated purchase separately, use an existing debit, full installment amount preview, the same subscription payment twice.
- **App.** Only accessibility identifiers and DEBUG fixtures. No ledger, privacy or storage change.

**Claude**

- **Compiler errors are visible again.** `prepare` publishes its errors as annotations; before, a failed compilation would have shown no reason without a sign-in. The `ipa` job does the same for the Release build (found by ChatGPT in its second review). `check-architecture-guards.sh` now requires this of every job that runs `xcodebuild`.
- **«Скасувати» in the duplicate payment dialog** has its own identifier. The test no longer takes the button of the editor behind it and checks that the editor stays open with one payment. It waits up to 10 seconds for the button before it uses the tap outside the dialog (also from ChatGPT's second review).
- **The duplicate payment dialog is closed the iOS 26 way.** Build `49392040387`: `testDuplicateSubscriptionPeriod` failed twice, the dialog stayed open after a tap at the top of the screen. The test now looks for the cancel row of a sheet, the identifier, then the area outside the menu, and taps far from the button only when none exists.
- **A stalled app is sampled.** In build `49484861597` `testUseExistingDebitFromCheckout` failed twice: the app did not become idle in time (the first run while looking for the existing operation, the retry after «Підтвердити оплату» for 60 seconds); the log does not say why, and the save itself already runs off the main thread. When the test log stands still for 25 seconds, the UI job now samples the app for 3 seconds (`sample`, at most 6 times a run) and `Tests/ci-stall-sample.py` turns its main thread path into an annotation. The log is checked every 5 seconds, so 30-second pauses are not missed; only a sample of a running app counts towards the six; from the last log line the annotation keeps only the step time, a known XCTest action (also «Waiting for element» and «Check for interrupting elements»), whole quoted `qa.` identifiers and the test name, and says that other text was hidden (points from ChatGPT's two reviews). In build `49484861597`, attempt 2, the first run stopped while looking for the existing operation; only the retry reached «Підтвердити оплату»; the cause is not proven yet. Only code frames are recorded. Its self-test runs with the release gate checks.
- **The «та сама оплата» answer is tapped once.** In build `49435696778` `testManualSubscriptionPaymentIsNotRepeated` reached the question (the amount was `••••`), but iOS 26 listed the answer twice and the tap was refused. The test now takes the first copy by identifier and label and waits until it can be tapped.
- **A hung UI run is stopped and finished, not waited for.** In build `49435696778` part 2/4 stood still for 3 h 20 min after a SpringBoard crash until the job limit cancelled it, without a report. Each `xcodebuild` run now stops when its log has not grown for 25 minutes or its time is up (150 minutes for the first run). All tests of a part end at most 175 minutes after the job started, so a part with its reports fits in about 190 minutes; the job limit is now a 200-minute backstop and the report export has 10 minutes. A retry starts only if about five minutes a test are left, checked again after the simulator restart (ChatGPT). Simulator commands have their own limits.
- **Stopped and unfinished tests are run again.** A test stopped by its 20-minute allowance prints no "failed" line, so it was not retried, and the final check would have refused the part anyway (found by ChatGPT in the log of part 4/4). `Tests/ci-ui-results.js` now reads failures from both the log and the xcresult summary, and the same reading chooses the retry and checks the result. Failed tests and tests that never finished run once more on a restarted simulator. If the first result cannot be read, the whole part runs once more; readable results that contradict each other stop the part instead (found by ChatGPT). More than five failures, also those stopped by the allowance, still mean a real break. New cases in `Tests/ci-ui-results.test.js`.
- **OCR test waits with narrow queries.** `testRealVisionOCRPopulatesTwoColumnInstallmentFields` timed out while searching every element on screen. It now looks only at buttons and texts.
- **A UI test gets at most 20 minutes.** In build `49392040387` part 4/4 stopped after a launch in `testApprovedDesignMatrixScreenshots` and waited until the build was cancelled (found by ChatGPT in the log). Now such a test is stopped and the part goes on.
- **The «+» check waits.** `testApprovedDesignMatrixProScreenshots` failed because the «+» was found but not tappable at that moment (ChatGPT, log line 349). The check now waits up to 10 seconds and, if it still fails, saves a screenshot and says where the button and the window are. A real covering of the button is not excluded yet.
- **Time limit of a UI part: 150 → 240 minutes.** In build `49346674543` part 2/4 was stopped by the limit on a slow Intel machine after 111 minutes of tests.

# Rules for two assistants · 2026-12-14

- `AGENTS.md` has a new section on how Claude and ChatGPT share the work: one writes, the other reviews, separate branches, what a review and a hand-over must contain. No code changes.

# ChatGPT update reviewed, build errors fixed · 2026-12-14

Base: the files uploaded to `main` on 2026-12-14 (`7ad0820`). Build `7ad0820` did not compile and its regression failed. The fixes below have not been built yet.

**Came with the upload**

- **Duplicate purchases.** A new manual expense that looks like a saved one on the same account is shown for review before saving. An incoming event can be linked to a saved expense; the balance does not change and no record is removed.
- **«Вхідні операції».** A filter by source and reason, and the page «Журнали та звірка».
- **Payments.** The amount left after a payment, «Підставити всю суму боргу», and using an existing debit instead of a new one. A subscription paid twice on one day asks first. Reminders keep their local hour across a clock change.
- **Privacy.** More amounts in contracts, payment history and reconciliation follow the masking rules. A card number in groups of four is redacted.

**Fixed**

- **Compilation.** In «Усі платежі» the message of the delete dialog had no parameter for the record, so the compiler gave up on the whole page.
- **Regression.** `check-51.sh` cut the payment code up to a marker, but a second `extension Store` after the marker started the cut again and pulled in the screens. The cut now ends at the marker.
- **Editor.** The long condition of «Повторити» is split into short steps with the same rules, so it cannot hit the same compiler limit.
- **Guard.** `check-architecture-guards.sh` refuses a `presenting:` dialog whose message has no parameter.
- **Repository.** `finami-proposals.html`, a local mock-up page, is removed from the repository and ignored.

# UI tests steadier on slow build machines · 2026-12-14

Build `674e1a5`, first attempt: compilation, regression and UI part 4 passed; parts 1, 2 and 3 failed. The app code is not changed here. Not built yet.

- **Part 2** ran no tests: the system stopped the test runner before it connected. The existing single retry after a simulator restart now covers this message too, still only when no test has run.
- **Part 3, `testReminderEditorProtectsChanges`.** The test typed before the field had the keyboard. This and the other plain text fields now use `typeInto`, which waits for the keyboard focus.
- **Part 1, `testCompactAccountGridAlignmentAndDetails`.** The test measured the cards before the list had replaced the grid. It waits up to 30 s instead of 5 and repeats the tap once if the segment is not selected. The checks are the same.

# «Змінити головну», one attention card, no links card · 2026-12-10

The owner approved the mock-up. Studio homes only; the ledger, privacy and the stored block settings are unchanged. Not built yet.

- **«Змінити головну».** The «…» menu of the home opens it.
  - Every block on the page gets a red minus that hides it, «Власні кошти сьогодні» included. While editing, the blocks do not open anything.
  - Below them, «Інші блоки» lists the blocks drawn by the shared view, each with a minus.
  - «Приховані» lists the switched-off and collapsed blocks with a green plus that brings each back. «Без головного числа» shows there as «Власні кошти сьогодні». A retired block is never offered.
  - «Порядок блоків» and «Розміри й налаштування блоків» are at the bottom of the mode, so they left the «…» menu.
  - «Готово» at the top ends the mode, and so does leaving the page.
  - The long-press menu of a block still works outside the mode.
- **One attention card.** The line «Потребують уточнення: N» shows only when the «Потребує уваги» card is off, so the same number is not shown twice.
- **No links card.** «Рахунки · Операції · Майбутні платежі» was removed from «Класичний». The same places are in the bottom menu, the «Рахунки» button at the top and «Майбутні платежі».
- **One write for switching a block.** «Блоки головної» and the new mode share `Store.setDashboardBlock`, which clears the collapsed mark in the same write.
- **Tests.** `check-home-redesign.sh` covers the mode and the two removals. `check-studio-hidden-blocks.sh` follows the shared helper.
- **Flaky UI test.** Build `2b443c6` compiled and passed the regression and three UI parts. `testCompactAccountGridAlignmentAndDetails` measured the account cards before they had moved from the grid to the list (16 against 206 points), and its retry could not start the simulator. The test now waits up to 5 seconds for the cards to settle. The Accounts screen itself was not changed.

# Review fixes on the redesign branch · 2026-12-10

Branch `finami-home-redesign`. Build `fce42d2` compiled and passed the regression and all four UI test parts; the changes below have not been built yet.

- **Build fix.** Two declarations had ended up on one line in `FinamiMoreView.swift`; the source manifest is refreshed.
- **Subscriptions, monthly sum.** A yearly or weekly price is rounded to the nearest kopiyka without adding first, so even the largest amount cannot overflow. The results for ordinary amounts are unchanged.
- **Reports, strip of days.** A week is one row of seven wide cells instead of seven cells in a row of sixteen.
- **Subscription photo.** The row says that the photo stays on this iPhone and is not in the backup.
- **Whole-code scan.** Force unwraps, index access, `abs` of amounts and the `[0]` reads were checked; every one has a guard or bounded input. Encoding is UTF-8 without BOM and LF everywhere.

# Operations, Reports, «Ще», «Швидка дія»: the approved mock-up · 2026-12-10 (local candidate, not committed)

The owner approved the mock-up with one change: «Витрати / Доходи / Перекази» go into «Фільтри». In «Звітах», «Витрати по днях» becomes a strip of days. These are Studio pages only. The classic layouts, the ledger and every identifier are unchanged.

- **Operations.**
  - One «Фільтри · N» capsule on the page. The chosen type shows as its own capsule with ✕.
  - Everything else is on one sheet: type, period, account, category, «Лише непереглянуті», plus «Більше» (sort, bank, amounts, style). The sheet has «Скинути» and «Показати операції: N».
  - The toolbar no longer has «+» or the sliders.
  - A row shows the category emoji or icon in its colour and «категорія · рахунок». The kind and the date, which repeated the day title, are gone.
  - The inbox reads «Вхідні · 28» with «25 нових, 3 уточнити» under it.
  - The day sum uses the same «−» and kopecks as the rows, and a sum that would overflow is left out.
- **Reports.**
  - There is no title card.
  - The account and the period kind are capsule menus, with the month and its arrows under them. «Поточний» shows only when another period is chosen. The note about rates is under ⓘ.
  - «Витрати по днях» is a strip of days, brighter for a larger expense, with the largest marked. With a year selected, the strip shows months.
  - «Категорії витрат» has a new icon and colour, and no note under the list.
  - In «Групи», each group has a colour, its first category's emoji, a share, a bar and its amount in the text colour. A group of one category is an ordinary row, and an opened group lists its categories.
  - «Доходи та витрати» shows income and expense side by side, one bar of their proportion and the difference. Shares and bars hide with the amounts.
- **«Ще».**
  - The «Інструменти» card, the two big cards and «Щодня» are gone. The search is at the very top, and the version appears only at the bottom.
  - There are four sections: «Планування», «Гроші й банки», «Налаштування», «Допомога і перевірка». Each tool has its own icon, and the English titles are now Ukrainian.
  - «Захист та резервні копії» is only the ⚙︎ button now, so there is one entry for it.
  - «Компактні ілюстрації» is now «Дрібні іконки», next to the design row in one card. Both of its states were redrawn.
  - Every destination and identifier is kept exactly once.
- **«Швидка дія».** The actions are in one grouped card with thin dividers. The rows are lower but still at least 48 points, and the titles wrap with large text instead of being cut.
- **Tests.** `check-home-redesign.sh` now checks the four screens. `check-build132.sh` expects no title card on «Ще».
- **Validation.** Local bracket and source checks only. The code has not compiled yet: compilation and the tests run in iOS CI. Not checked on a simulator or a device, so there are no screenshots yet.

# Home redesign: the approved mock-up · 2026-12-10 (local candidate, not committed)

The owner approved the home mock-up («Синій», dark) with three changes: a choice of the main figure, subscriptions with logos, and category icons. Same ledger, same privacy rules. Nothing is recalculated in a view's body beyond the display helpers.

- **Main figure.** The figure at the top can show:
  - «Власні кошти сьогодні» (as before, the default);
  - «Витрати за місяць»;
  - «Доступно сьогодні за бюджетом»;
  - «Прогноз на кінець місяця»;
  - «Без головного числа».
  
  It is chosen in the long-press menu of the block and in «Блоки головної». Each figure follows its own block's privacy. A chosen account still shows its own figure. A new, optional preference `homeHeroFigure` is used; an unknown value reads as the default.
- **Subscriptions.** The block is drawn in the Studio style, no longer by the old concept view. Each row has a logo (or a coloured letter tile), «через N днів» and the price. The monthly sum is in the title only when every active subscription is in UAH, none is hidden, and nothing overflows, so no hidden price follows from it.
- **Logos.** Eight popular subscriptions were added as original letter tiles, not official logos: Apple (APPLE.COM/BILL, Apple One), Claude, Telegram Premium, Duolingo, Canva, Notion, Deezer, Gemini. There are now 52 brands.
- **Categories of expenses.** The block is drawn in the Studio style, with a share in % and a bar against the largest category. The privacy rule is unchanged: if amounts are hidden, the list is not shown.
- **Operations.** On the home, a row shows the category's emoji or symbol and one line «категорія · коли». The legacy rows are unchanged. The symbol table now covers restaurants, alcohol, tobacco, discounters, communications and more, and reads every apostrophe form (ʼ ’ '). «Без категорії» is a question mark.
- **Reminders.** «+» and «Усі» are in the title row. Each reminder has an icon by what it is for and «через N днів» on the right, and the nearest one is highlighted.
- **Budget.** With no budget, the block is an invitation «Задати бюджет» instead of an empty card.
- **Own photo for a subscription.** The subscription editor has a «Своє фото» row. The photo is kept on this device only, like a brand photo, and is removed together with the subscription. Without a photo, the home shows the logo or the letter tile.
- **Category colours.** On the home, an expense tile has one stable colour per category, and «Без категорії» is grey.
- **«Порядок блоків».** On a Studio home it no longer lists «Загальний баланс» or the blocks hidden there.
- **Gallery thumbnails.** Rows have coloured tiles, as on the redesigned home.
- **Tests.** New `Tests/check-home-redesign.sh`. `check-build130.sh` now expects 52 brands and recognises the new ones.
- **Validation.** Local bracket and source checks only. Swift compilation and the tests have not run yet; they run in iOS CI. Not checked on a simulator or a device, so there are no screenshots yet.
# Home: hidden blocks, «Загальний баланс», payment calendar · 2026-12-10 (local candidate, not committed)

The first fixes from the owner's screenshot notes. No layout redesign yet; the new look of the blocks waits for an approved mockup.

- **A hidden block is gone from the home.** On the Studio homes, a collapsed block is no longer drawn as a one-line row in the old style. It is hidden. The reminders card no longer stays on the page while its block is switched off. Reminders stay reachable from «Потребує уваги» and «Ще».
- **«Блоки головної».** On the Studio homes, the switch of a collapsed block reads off. Switching a block on also clears its collapsed mark, in the same write. Reordering keeps every block in place, including a block the list leaves out. The legacy homes are unchanged.
- **«Загальний баланс» is retired from the Studio homes** at the owner's request. It is neither drawn nor offered in «Блоки головної». A stored block and its settings stay readable, and the legacy QA fixtures keep it.
- **«Власні кошти» without the one-line duplicate.** On the Studio homes the block no longer has the «Компактний» row that repeated the sum of «Рахунки»; a stored «Компактний» shows «Середній», and «Блоки головної» offers only «Середній» and «Великий» there. The block can still be switched off in «Блоки головної» or with «Прибрати з головної». The widget is unchanged.
- **No nagging after a removal.** The offer «Налаштувати показники · Увімкнути основні показники» shows only when the home has none of its main blocks left, not after one was removed on purpose.
- **Payment calendar.** Overdue payments come first. An empty list under a chosen day says «Немає платежів на цей день», so it no longer reads as a contradiction of «Прострочено» under it.
- **Tests.** New `Tests/check-studio-hidden-blocks.sh` (pure selector and reorder, plus source checks), registered in `run-regression.sh`.
- **Validation.** Local bracket and source checks only. Swift compilation and the tests have not run yet; they run in iOS CI. Not checked on a simulator or a device.
# Step V: subscriptions in the statement review · 2026-12-09 (local candidate, not committed)

The cards follow the approved step B mockup. The owner asked to go straight to code. Nothing is linked or created without a tap. All test data is invented.

- **Payment of an existing subscription.** An expense row gets the card «Оплата підписки «…»» when:
  - every word of the subscription name appears in the bank description, also glued together («YouTubePremium»);
  - the price is the same;
  - the date is 10 days before to 35 days after the next payment.
  
  «Зарахувати як оплату підписки» goes through the usual payment path (`finamiConfirmPayment` in `.existing` mode), and the next date moves on by one period. It is not offered:
  - for a paused subscription;
  - if a payment was already recorded within a week;
  - for a USD subscription on a UAH account. The card then says to mark that payment in the subscription itself.
- **New subscription.** «Схоже на підписку» appears for:
  - a known service on its first charge: YouTube, Netflix, Spotify, Apple, iCloud, Google One, MEGOGO, SWEET.TV, ChatGPT, Claude and others;
  - the same merchant and amount about a month apart, up to a year back, from earlier operations and this statement.
  
  «Створити підписку» asks for the name and the period. After the import is saved, the subscription is created, and this charge becomes its first payment. In UAH it is also linked to the operation. A foreign charge keeps its original USD price.
- **Fixed after a second review of steps A, B and V (same day):**
  - **Links after the save could be refused.** A payment confirmation goes into the store's queue, and while it is saving a direct change is refused («база зайнята»). So after the first «Зарахувати як платіж» in a save, a new installment, a historical link or a new subscription from a later row was refused. Now every direct change is written first, and the confirmations are queued after them.
  - **The same payment could be chosen from two rows.** Only one row can now be the current payment of an installment or the payment of a subscription. Other rows say that it is already chosen; older payments of a contract can still be linked as history.
  - The installment card masks the monthly amount for a hidden payment too.
  - A charge that is both a recorded operation and a row of this statement counts once among the monthly repeats.
  - The test builds the new subscription with a Kyiv calendar, so the date check does not depend on the runner's time zone.- **Fixed in step B code (not yet compiled in CI):** `finamiPlainUAH` compared the non-optional `BankRow.currency` with nil. With `-warnings-as-errors` that would have stopped the build.
- **Files:**
  - new `Finora/FinamiStatementSubscriptions.swift`;
  - `Finora/BankImport.swift`: subscription card, the «Нова підписка» form, linking after the save. Hints are worked out once per database version, not in the body;
  - `Finora/FinamiStatementLinks.swift`: the fix above;
  - new test `Tests/check-statement-subscriptions.sh`, registered in `run-regression.sh`.
- **Checks run locally:** brackets, source checks and the whole-tree checks pass.
- **Not run:** Swift compilation, the Swift tests and simulator checks.
# Step B: transfers between own accounts and installment payments in the statement review · 2026-12-09 (local candidate, not committed)

Built from the owner-approved mockup. Every suggestion waits for a tap; nothing is joined, linked or deleted automatically. All test data is invented.

- **A transfer whose other side is already recorded.** On «Перевірити імпорт», a row the bank did not classify gets the card «Схоже на переказ». The pair is a recorded operation on another own UAH account with the same amount within 36 hours. A card number in either description must name that account; without one, the card appears only if there is exactly one such operation.
  - «Записати як переказ» turns both into one transfer. It keeps the recorded id, both bank keys and both import batches.
  - Balances don't change, and the amount leaves spending and income.
  - «Це різні операції» leaves both as they are.
  - Never offered for rows with a fee or a currency conversion, or for operations linked to a payment, a refund, a scan or a capture.
- **A transfer whose other statement is missing.** If the card number names another own account, the row can be recorded as a transfer now. When that account's statement is imported, its row is offered to link to this transfer (the existing «Можливий дубль» flow), so nothing is counted twice.
- **An installment payment.** A credit repayment row finds a contract by its contract digits; without digits it uses the planned amount. «Інша розстрочка…» lets the owner pick another contract.
  - A payment near or after the due date moves the schedule through the usual payment path, `finamiConfirmPayment` in `.existing` mode («Зарахувати як платіж N з M»).
  - An older payment is linked only as history, without moving the schedule («Позначити як уже врахований платіж»).
- **A new installment from a payment.** When no contract fits, «Створити розстрочку» asks for a name, the number of payments and how many are paid. The contract is created after the import is saved, and this payment becomes its history.
- **Files:**
  - new `Finora/FinamiStatementLinks.swift`: pure suggestions and the transfer built from the owner's tap;
  - `Finora/BankImport.swift`: cards, counts, the import proposal, linking after the save, and the small «Нова розстрочка» form;
  - new test `Tests/check-statement-links.sh`, registered in `run-regression.sh`.
- **Checks run locally:** brackets, source checks and the whole-tree checks pass.
- **Not run:** Swift compilation, the Swift tests and UI or visual checks on a simulator. CI has to run them.
# Step A: statements as the banks issue them · 2026-12-09 (local candidate, not committed)

No UI changes. All test data is invented; no real statement is in the code, the tests or the archives.

- **Privat, signed PDF.** Приват24 issues the statement as a signature file (CMS/PKCS#7) that keeps the `.pdf` name. `StatementPDF.read` now reads the bytes and takes the PDF from inside the signature (`bankPDFData` / `bankUnwrapSignedPDF` in `BankCore.swift`). Both cases are handled: the whole PDF in one block and the PDF split into chunks (BER). The signature itself is not verified. The Privat parser still checks every row against the running balance and the totals.
- **PUMB, statement totals.** The bank totals count only operations whose operation date is inside the period «За період з … по …». Rows dated earlier but posted inside the period are still listed and imported, but the totals comparison leaves them out (`pumbStatementPeriod`, `pumbFinishBatch`). The import note says how many such rows there are; if the previous statement was already imported, they are not added again.
- **PUMB, rows without an operation type.** Before, these were rejected. Now `pumbUntypedRow` reads them, and the direction comes only from the bank's totals. The rows must close exactly one gap (credits or debits) while the other gap is already zero. Otherwise the row is skipped and the difference stays visible. `pumbRow` still never guesses a direction.
- **PUMB, totals page.** The totals are read from the last page that has them, not blindly from the last page (`pumbSummaryPage`).
- **OTP.**
  - The account is identified by «Номер рахунку» in the header (`statementIBAN`).
  - «Розстрочка (регулярний платіж)» is classified as an installment payment (`creditRepayment`), not an unclassified debit.
- **New test:** `Tests/check-import-statements.sh`, registered in `run-regression.sh`.
- **Checks run locally:**
  - The signed-PDF unwrap algorithm was ported 1:1 to Node and run on the owner's real Privat file, locally only. The PDF inside matches the earlier manual extraction byte for byte, plus the final newline.
  - Brackets, source checks and the whole-tree checks pass.
- **Not run:** Swift compilation and every Swift test, including the new one. There is no Swift on this PC; CI will run them.
# CI fix after ae39f98 · 2026-12-09 (local candidate, not committed)

- Quick Compile #51: compilation and `check-load-database` now pass.
- `check-build132` stopped on «unlocalized date in Finora/FinamiReports.swift». The week/custom period title (`intervalTitle`, from fbe9aa4) passed the locale through a variable. The check requires `Locale(identifier: "uk_UA")` on each formatting line, so it is written there now. The text shown is unchanged.
- Checks run locally (Node ports, no Python or Swift on this PC):
  - every Python assertion of `check-build132`;
  - the whole-tree greps of `check-architecture-guards` and `check-build115…132`;
  - `check-focus-month` greps.
  
  All pass.
- Not run: Swift parts and `check-import-generic.sh`.
# CI fixes after 9acd0ef · 2026-12-09 (local candidate, not committed)

CI on 9acd0ef: the app and the UI tests compiled. One regression check and five UI tests failed. `testAllUpcomingPaymentsAndArchive` failed once and passed on retry.

- **Regression `check-load-database.sh`.** It compiles the real `loadDatabase` with stub models. The new call `adoptAttentionBlock()` (from fbe9aa4) needs the full `DashboardItem`.
  - The harness now has a no-op stub.
  - Two `grep` checks keep the real call and its definition.
- **`testOnlyEightStudioDesignsAvailable`, `testAppearanceSheetsSelectionAndPersistence`** (missing `qa.quick.design`). The «Інструменти» menu (fbe9aa4) builds its sections with `LazyVGrid`, so «Finami Design» exists only near the viewport. The tests swiped down only. Both now use `openMenuItem`, which scrolls both ways.
- **`testStudioTabsCoreFlows`** (missing `qa.reports.summary`). The overview stack's `accessibilityIdentifier("qa.reports.overview")` overrode the inner card's identifier. The stack is now `.accessibilityElement(children: .contain)`, so both identifiers exist. `FinamiReports.swift` changed.
- **`testStatementImportOpensFromTools`.** The test opened the legacy menu, which the default QA launch shows (no design set), and the new entry was not there.
  - The test now launches a Studio interface.
  - The legacy menu also gets «Імпорт виписок PDF / Excel» (`qa.statements.open`), so a database without a design shows it too.
- **`testCollapsedDashboardPreviewPersistsAndRespectsPrivacy`** (likely cause, not confirmed: logs need a GitHub sign-in). With the new «Потребує уваги» block the page is longer. The header found by swiping can sit behind the «Додати операцію» bar: it reports `isHittable`, but the tap lands on the bar. The test now moves in small steps until the control is between the navigation bar and the bottom bar.
- Checks run: brackets, source assertions (ALL PASS), tabs checks. Not run: Swift and UI tests (CI will run them).
# Statement import I1–I5 · 2026-12-09 (owner-approved plan; local candidate, not committed)

- **I1: Excel and CSV from any bank.** `BankCore.swift` adds `bankCSVRows`, `bankTableColumns`, `bankGenericBatch` and `bankTableBatch`.
  - The OTP template is tried first and is unchanged. Any other table is read by its header words: date (or date + time), amount (or debit/credit), account currency, original amount/currency, description, category, MCC, fee, status, type.
  - CSV: UTF-8 or Windows-1251; `;`, `,` or tab.
  - Never recorded: rows of a non-UAH account currency, and declined or pending rows. They count as skipped.
  - A positive amount whose type says «Списання» becomes spending.
  - The bank name is taken from the title above the table or from the file name.
  - The first worksheet is read even when it is not named sheet1.
  - `.csv` can be chosen. `.xls` shows «збережи як .xlsx чи CSV» (`BankFailure.oldExcel`).
- **I3: one operation from two files.** `FinamiEarlierImportIndex` (`FinamiStatementMatch.swift`) finds a matching operation already imported to the account:
  - inside the statement's dates;
  - with a bank key this statement does not repeat;
  - with the same amount within 36 hours.
  
  The row shows «вже імпортовано з іншої виписки» and is not recorded until the owner turns it on. Nothing is deleted or merged.
- **I4: categories learn from the review.** Each spending/income row of «Перевірити імпорт» has a category picker. After the import is saved, the choices become merchant rules through the existing `finamiRememberMerchant`, so the next statement gets them automatically.
- **I5: remove a statement and keep its operations.** «Історія імпорту» has two actions:
  - «Прибрати виписку, операції залишити» stores the batch id in the new optional `Database.closedImportBatches`. Older copies decode it as nil. The operations, bank keys and batch ids stay, so a re-import adds nothing twice. «Прибрані виписки» can bring an entry back.
  - «Видалити виписку разом з операціями» is the former «Скасувати імпорт», with the same confirmation.
- New regression check `Tests/check-import-generic.sh`, registered in `run-regression.sh`.
- Checks run: brackets, source assertions (ALL PASS), tabs checks.
- Not run:
  - Swift compilation, `check-import-generic.sh` and the UI tests (no Swift on this PC);
  - real bank files: owner samples of ПУМБ, ПриватБанк and ОТП are still to come.
# Fix 2026-12-09 — CI compile error; statement import one tap away (local candidate, not committed)

- CI (commit fbe9aa4) failed with one error: `FinamiReportCore.swift:187` value of type 'DateInterval' has no member 'add'. The new `init(... previous: DateInterval ...)` parameter hid the stored totals `previous`; it now writes `self.previous`.
- `.github/workflows/build.yml` and `quick-compile.yml` were stored with CRLF in the working folder, so the source check reported them CHANGED (a warning). Both are LF now; the manifest was rewritten (330 files).
- The owner could not find the statement import. It was three steps deep: «Інструменти» → «Виписки та імпорт» → «Банківські виписки».
  - «Інструменти» → «Щодня» now opens «Імпорт виписок PDF / Excel» (`BankCenter`) directly (`qa.statements.open`). It is the first default item of «Часто».
  - The hub is «Імпорт, експорт та історія» (`qa.smart.hub` kept). Inside it, «Банківські виписки PDF / Excel» is the first row (`qa.hub.statements`).
  - New UI test `testStatementImportOpensFromTools`.
- What can be read is unchanged: Privat, PUMB, A-Bank PDF, OTP XLSX, UAH accounts. The plan for any bank (I1–I5) waits for approval.
- Checks run: bracket balance, the Node port of the check-build131/132 source assertions (ALL PASS), tabs checks. Not run: Swift compilation, tests.
# Cleanup 2026-12-09 — unused chart code removed (owner-approved: «Так, видаляй»)

- Removed `Finora/FinamiInsightsChart.swift` (`CashFlowPoint`, `AnnualCashFlowChart`), `FinamiDesignPeriodChart` in `FinamiDesignCharts.swift` and `chartPoints` in `FinamiReports.swift`. Nothing named them after the Reports redesign (screens, tests, project). `FinamiDesignWaterfall` stays: Reports use it.
- `Tests/check-build132.sh`: the B134 axis assertion read the removed chart; it now checks that the Reports bars use months for a year (`if annual { return .month }`).
- `.github/finami-source-manifest.json` rewritten: 330 files.
- Checks run: bracket balance, the Node port of the check-build131/132 source assertions (ALL PASS), tabs checks. Not run: Swift compilation and tests.
# Improvements 2026-12-09 — items 2–11 of the review (local candidate, not committed)

- Approved by the owner item by item: 2 «Зроби щоб все правильно було», 3 «Давай», 4, 5, 8–11 «ок», 6 «ок (якщо це в $ транзакція)», 7 «на сьогодні».
- 5 · Operations: the day sum is now shown for every day, also with a USD account. `Operation.amount` is the hryvnia value for every account (the dollars are in `sourceMinor`), the same values Reports sum. Masking is unchanged.
- 6 · USD rate: a total over the included accounts counts a USD account as 0 while no rate is set. Then it now says «Потрібен курс USD» instead of the smaller sum, as Home already did: the Accounts header totals, the dashboard blocks of account totals, «Кредити» (limit, used, unused) and the credit summary. Credit totals ask for the rate only when a USD account is a credit one (`Store.allTotalsNeedRate`, `creditTotalsNeedRate`). Masking comes first. Single operations in dollars keep their own amounts.
- 7 · Export: the accounts sheet is «Баланс на сьогодні» (`todayBalance`), the same moment as every screen. Reconciliation keeps the whole ledger.
- 4 · Planned: operations dated after today are left out of the balances since S1, so they are listed. Home under «Власні кошти» (`qa.home.planned`) shows «Заплановано: N · ±сума»: what they will change in own funds (each account counted as max(0, balance), as the figure above). The Accounts tab row of each account (`qa.studio.account.planned.<id>`) shows the change of that account's balance. Cached per financial revision and day. The count is shown also when amounts are hidden; the sum follows the same privacy as the figure, «—» when the rate is missing or a sum overflows.
- 8 · Restore: after a successful restore of a copy with active reminders, one alert offers «Встановити» (the existing `activateReminders()`) or «Пізніше». Recovery at launch never asks. Nothing is scheduled without the button.
- 9 · Privacy: new `FinamiPrivacyPolicy.masksBalanceTotals` (global switch or a hidden account). Every included account that is not hidden already shows its own balance, so the sum of balances or limits reveals nothing new. A hidden subscription or hidden operation therefore no longer hides «Власні кошти» on Home, the Accounts totals, the widget and the dashboard blocks of account totals. A hidden account still hides them all. Operation totals (income, spending, categories, budget, forecast, reports) keep `masksAggregates` unchanged.
- 10 · Reminders: `Store.reminderNextDates(now:)` computes the next notification of every reminder once per database version. It keeps them until the earliest one passes, at most an hour. The reminders list, its calendar and the Home reminders block read it instead of computing every row on each drawing. Nothing is scheduled there.
- 11 · Reports: the chosen week and own period are kept like the month (`finami.reports.week`, `.from`, `.to`). 0 follows today; a damaged or reversed value falls back to «this month to today». «Скинути період» clears them.
- 2 · UI tests on a Studio interface:
  - `testStudioTabsCoreFlows`: Operations search; Reports period and summary; Reminders with the test notification.
  - `testStudioPlannedOperationsAreShown`: an income in ten days is listed on Home and on its account.
  - `testStudioMaskedAccountHidesBalanceTotals`.
  - `testStudioHiddenSubscriptionKeepsBalanceTotals`, with the new QA flag `--finami-qa-hidden-concept-subscription`.
  - The parts of CI pick them up by themselves (Tests/ci-ui-shards.py).
- 3 · `.github/finami-source-manifest.json` was rewritten from the current sources (331 files) by a Node port of `Tests/ci-source-manifest.py --write-baseline`, because Python is not installed here. It has 10 files that were missing from the old list and were already on the CI branch. Files changed: 70. Files missing: 0.
- Checks run: bracket balance of every changed file; the Node port of the check-build131/132 source assertions (ALL PASS); the tabs checks; the check-build118 reminder rules (two `holdReminders(for: `, no direct `ReminderScheduler.cancel/set/schedule`).
- Not run: Swift compilation, Swift tests, UI tests, device checks.
# Fix 2026-12-09 — one «Власні кошти» everywhere (S1), reminder notification check (R1, R2) (local candidate, not committed)

- Approved by the owner: «r1 r2 ok», «S1 ок».
- Found: «Власні кошти» was counted three ways — Home at the end of today; the Accounts tab and the account cards with operations dated later; the widget with UAH accounts only, skipping hidden ones. With a future-dated operation, a USD account or a hidden account the three sums differed.
- S1:
  - `Store.todayBalance(_:)`: the balance at the end of today, without operations dated later; cached per financial revision and day, keyed with the account's opening and control balance.
  - `cardPosition` uses it, so own funds, debt, available and unused credit of every account and all their totals are as of today. `totalOwnFunds` is now `ownFundsToday()`, so Home, the Accounts tab, the legacy homes and dashboard blocks show one value. `balance(_:)`, the account pickers, the non-credit balance of the account rows and «Окремі залишки» use the same moment.
  - `nativeBalance` is unchanged (the whole ledger): reconciliation, editors, the balance check of a scan and exports still use it. The reconciliation screen now computes its «Доступний кредит Finami» from that same full balance, so both of its lines describe one moment.
  - Widget: the same accounts and moment as Home (included accounts, USD at the current rate). When Home hides the sum (a private account or a hidden subscription), or the USD rate is missing, the widget shows «••••» with «Відкрий Finami, щоб побачити суму» instead of a smaller sum. New optional `FinamiWidgetSnapshot.ownMasked`; old snapshots decode unchanged. The caption is «Як на головній · на сьогодні».
- Reminders: the notification path (save → FinamiReminderSync → iOS) was checked and no fault was found. The likely cause is a reinstall or a restored copy: iOS drops pending notifications, and a restored copy never sets them by itself (by design).
  - R1: «Тестове сповіщення за 1 хвилину» in «Нагадування» (`qa.reminders.test`). It asks for permission if needed and adds one notification with its own identifier, so the reminder sync never touches it.
  - R2: after every pass of the sync (launch, return to the app, each save), `Store.trackMissingReminders(after:)` counts the active reminders without a notification on this iPhone into `remindersWithoutNotification`. Home's reminders block shows «Сповіщення не встановлено: N» (`qa.studio.reminders.missing`), and «Нагадування» shows a section with «Встановити зараз» (`qa.reminders.missing.set`), which calls the existing `activateReminders()`. FinamiReminderSync itself is unchanged.
- Checks run: bracket balance of the changed files; the Node port of the check-build131/132 source assertions (ALL PASS); the source rules of check-build118 (two `holdReminders(for: `, no direct `ReminderScheduler.cancel/set/schedule`). Not run: Swift compilation, the Swift tests that compile `WidgetShared/FinamiWidgetData.swift` (check-52, check-130, check-architecture-progress, check-stable-safety), UI tests, device test of notifications (CI and iPhone).
# Redesign 2026-12-09 — Операції, Звіти, «Ще» → «Інструменти» (local candidate, not committed)

- Approved by the owner: «1. А 2. А 3. Б 4. Інструменти». Only the Studio branches (Clarity and Finance Studio) change; the legacy views used by the default UI tests keep their layout.
- Операції (A):
  - The «Журнал» card with «Нова операція» and the add buttons is removed; the round «+» of the bottom menu adds (expense, income, transfer, voice, screenshot).
  - Order: search, type capsules «Усі / Витрати / Доходи / Перекази / Фільтри (n)», the inbox as one strip (same count, route and `qa.operations.inbox`), then the days.
  - A type chosen in «Фільтри» outside the four capsules is shown as its own capsule.
  - Day headers read «Сьогодні», «Вчора» or the weekday and date, with the day's income minus expense on the right. The sum is masked (••••) when any record of the day is private or aggregates are hidden; it is left out when an account of the day is not in UAH, when a sum would overflow, and for a day cut by «Показати ще».
- Звіти (A):
  - The page title is «Звіти» (was «Огляд фінансів»).
  - Periods «Тиждень / Місяць / Рік / Свій». A week and a custom period («Від», «До») live while the tab is open; the month stays shared with Operations and limits. Arrows move by a week or by the custom period's length. The stored `reportsPeriod` gains "week" and "custom"; old values read as before, unknown values as a year.
  - Core: `FinamiReportPeriodKind`, `FinamiReportSnapshot.periods(_:date:from:to:calendar:)`, and an init for any interval with the one it is compared to; the old init delegates to it, so month and year results are unchanged. The cache key now includes the previous interval and the bucket. Custom periods over ten years are refused; over 62 days the bars go by month.
  - Summary card: the category ring with «Всього» in the middle, and «Витрати», «Доходи», «Різниця» with the change beside it. The ring and the percentages are hidden whenever amounts or aggregates are masked, or charts are off.
  - The ring (also in the legacy donut) is now drawn inside its square, so it no longer spills over its frame or squeezes «Всього».
  - «Порівняти з: …» is a switch (`reportsShowComparison`) right under the summary; on, it shows the change in expense, income and difference, «Однакові дні / Цілі періоди», and for a month or year «Інший період».
  - Categories: a bar of the largest category's length and its share of expenses; hidden with the amounts.
  - «За рахунками»: one line per account with its net expense; the chosen figures open under it. The legacy view keeps the full panels.
- «Ще» (B) → «Інструменти»:
  - The title «Фінансовий центр» is now «Інструменти».
  - Search first; «Часто»: the last four opened tools (stored on the device as keys only; defaults «Вхідні», «Бюджети», «Звірка», «Курси»).
  - Two big cards: «Кредити» and «Платежі» with the number of upcoming payments.
  - Coloured grids of four: «Щодня», «Планування», «Банки», «Налаштування», «Діагностика». Every previous destination and identifier is kept; «Майбутні платежі» became the big card «Платежі» (`qa.commitments.open`).
  - Kept as it was: the «Фінансовий центр» heading of the analytics home's action queue, which is a different block.
- Tests: `Tests/check-build127.sh` no longer looks for the UI test removed with the simplified home and requires 52 scenarios. `Tests/check-build132.sh` now expects the Studio Operations page without a page intro (owner-approved) and checks the search, the capsules and the inbox strip instead.
- Checks run: bracket balance; the Node port of the check-build131/132 source assertions (ALL PASS); a Node check of the other source assertions that read the changed files (check-build127/130/132, check-focus-month). Not run: Swift compilation, the Swift report regression tests (check-preview6/103/105 etc., which compile `FinamiReportCore.swift`), UI tests, simulator screenshots (CI).
# Redesign 2026-12-09 — 1D: block sizes and the long-press menu on Home (local candidate, not committed)

- Approved by the owner from the mock-up of three sizes.
- Long press on a Home block: «Розмір» (Компактний / Середній / Великий), «Налаштувати блок» (the block's own settings in a sheet), «Прибрати з головної». Removing only switches the block off; «Блоки головної» switches it on again with its settings. The writes go through the explicit `Store.updateDashboardBlock(_:_:)`; the home itself still never writes.
- The sizes now change the main blocks of both interfaces:
  - Власні кошти: compact one line; medium the figure; large the figure with the month line, forecast and bar (as before, the default).
  - Доходи та витрати: compact one line with the change; medium the two tiles (as before, the default); large adds the average per day.
  - Рахунки: compact one line with the count and own funds; medium up to four cards (as before, the default); large up to eight.
  - Майбутні платежі: compact the count and the nearest date; medium two; large three, or five in the analytics view (as before, the default).
  - Останні операції (A list and B feed): compact today's count and sum; medium two operations (A) or three (B); large as before (the default).
  - Бюджет (A only; B shows it as a column of the facts card): compact the amount left today; medium as before (the default); large adds today's expense and the month budget.
  - Нагадування: compact the count and the next time; medium three (as before, the default); large five. With the block off, the card to add a reminder stays as before.
  - Потребує уваги: compact the inbox count; medium the card as before (the default).
- Each block's default size is its previous look, so homes with default sizes do not change. A size changed earlier in «Блоки головної» (which this home used to ignore) now takes effect.
- Privacy: every compact figure follows the same masks as the full block; the compact accounts sum is hidden when the accounts or own funds block is masked or any shown account is private. Counts and dates are not amounts and follow the existing card rules.
- Compact blocks take the full width; they are not paired in one row.
- Checks run: bracket balance; the Node port of the check-build131/132 source assertions (ALL PASS), including «the home has no s.change» and the action-centre routes. Not run: Swift compilation, UI tests, simulator screenshots (CI).

# Redesign 2026-12-09 — home blocks: «Потребує уваги» as a block, reset button name (local candidate, not committed)

- Approved by the owner (variants 2B and 3B of the visual options).
- «Повернути стандартні блоки» is now «Блоки за замовчуванням»; it does the same.
- New dashboard block `.attention` «Потребує уваги» (the card with «Вхідні операції», «Майбутні платежі», «Нагадування»). It is switched, ordered and hidden in «Блоки головної» like any block; the «Швидкі дії на головній» switch is removed. The Studio home shows the card when the block is on; other layouts show the count and open the same list.
- Compatibility: a stored block list without `.attention` gets it switched on, as the old switch was on by default. If the old switch was off (`qualityQuickActions == false`), `Database.adoptAttentionBlock()` adds the block switched off once at load, so the card does not come back; nothing is written until the next ordinary save. The `qualityQuickActions` field stays readable. A backup restored through another path than the launch load is not adjusted.
- «Блоки за замовчуванням» switches the new block on.
- QA fixtures: the Studio fixture switches the block on only with `--finami-qa-action-center`, as before.
- Found while checking 1D: the sizes in «Блоки головної» do not change the main blocks of the Studio home (власні кошти, доходи та витрати, рахунки, платежі, операції, бюджет, прогноз, нагадування); they apply only to the other blocks. 1D (long press: sizes and «Прибрати з головної») waits for an approved mock-up of each size.
- Checks run: bracket balance of the changed files; the Node port of the check-build131/132 source assertions (ALL PASS); the extracted ranges of the Swift regression tests still contain only Foundation code. Not run: Swift compilation and tests (CI).

# Redesign 2026-12-09 — removals requested by the owner (local candidate, not committed)

- Home blocks (Блоки головної): removed the «Поточна / Спрощена» picker, the simplified home itself (FinamiSimpleHome.swift) and «Мої конфігурації головної» (FinamiDashboardPresetsView.swift). The stored `simpleHome` and `dashboardLayoutPresets` stay readable and are ignored, so an older backup still opens; a stored «Спрощена» now opens the normal home. `FinamiDashboardLayoutPreset` stays (regression test check-build63-layout).
- Removed the «Назва вкладки» section; the tab, the bottom menu and the large title always say «Головна». The stored `homeTitle` stays readable.
- Studio home: removed the «Грудень» capsule that opened Reports and the row «Додати · Переказ · Звірка · Ще». Adding stays on the round button of the bottom menu; the «Швидкі дії на головній» switch now controls only the «Потребує уваги» card.
- Reports: removed «Динаміка місяця / року» and its «Річна діаграма» switch. The «chart» key stays in the stored block order and is not shown or offered.
- `FinamiQuickMenuTile` (used by «Ще») moved from the deleted file to FinamiMoreView.swift unchanged.
- UITests: removed testAlternateHomeCanBeEnabledAndRestored (the simplified home no longer exists). 52 UI tests remain; the four-part split adapts by itself.
- No change to ledger data, amounts, privacy masking or identifiers of the remaining controls.
- Checks run: bracket balance of the changed Swift files; the Node port of the check-build131/132 source assertions (ALL PASS); no remaining references to the removed types. Not run: Swift compilation, regression and UI tests (CI).

# CI 2026-12 — stronger UI test retry, re-runnable artifacts, category test focus (pushed to finami-ci-shards as 7629966)

- simulator.yml, retry of failed tests: up to 5 failed tests are retried (was 3), and the simulator is restarted (shutdown, boot, bootstatus, 30 s) before the retry. Why: in manual run 48250157389 part 2/4 lost 5 tests at once to a slowed-down simulator (screenshot, UI query and terminate timeouts), so the retry did not start; parts 1, 3, 4 and regression passed.
- simulator.yml, every `upload-artifact` step has `overwrite: true`, so «Re-run failed jobs» replaces the part's earlier result instead of failing on the same artifact name.
- UITests: new `typeInto(_:_:)` taps the field and types only after it reports keyboard focus (up to 3 taps, 5 s each); `testCategoryIconAndNamePersist` uses it. Why: it failed with «Neither element nor any descendant has keyboard focus» in 2 of the last 3 runs. Test-only change; no app code.
- Checks run: whitespace/indentation of simulator.yml; bracket balance of UITests/FinamiUITests.swift; the four-part split previewed with the Node mirror (53 tests, 13/14/13/13, unchanged). Not run: Swift compilation of the test and the workflow; `hasKeyboardFocus` is read through key-value coding on XCUIElement, verified only on CI.

# CI 2026-12 — one retry of failed UI tests (pushed to finami-ci-shards as 27ef347)

- simulator.yml, UI test step: when 1–3 tests of a part fail, only those tests run once more on the same machine, into a separate `FinamiQA-retry.xcresult` / `ui-tests-retry.log`. More than 3 failures are not retried. The failed names come from the `Test Case '-[…] failed` lines of the first log.
- Part gate: green only if every first-run failure was retried and all of them passed (first failed count = retried count, retry passed = retried count, retry failed/skipped = 0); passed = first passed + retry passed. It writes `part-result.json`.
- ui-gate now reads `part-result.json` of each part (it exists only when the part gate passed) instead of the raw first summary, and repeats the names of tests that passed only on the retry as a warning.
- Export and annotations also cover the retry summary, log and attachments.
- Own retry instead of `-retry-tests-on-failure`: a report says Xcode 26.2 does not retry UI tests with that flag, and the own retry keeps the first failure visible.
- Why: in the first four-machine run (e89d7d2) three tests failed that passed in 27cc28e (testCategoryIconAndNamePersist: keyboard focus; testPumbZeroNextPaymentOCR: switch value; testAllUpcomingPaymentsAndArchive: row still present after 8 s). Their test code is unchanged and the app changes in those screens are display-only, so they look timing-dependent; a retry tells this apart from a regression.
- Checks run: whitespace/indentation of simulator.yml; the failed-name extraction run with the bundled sh on sample log lines (two names, duplicates removed, correct `-only-testing` arguments). Not run: the workflow itself.

# CI 2026-12 — one retry when the UI test runner does not start (pushed to finami-ci-shards as 25e5317)

- simulator.yml, UI test step: if xcodebuild fails with «failed to initialize for UI testing» / «Timed out waiting for AX loaded notification» and no test case has started, the simulator is restarted and the part runs once more. A real test failure is never repeated. The first attempt's log stays as `ui-tests-first-attempt.log`.
- Why: the first four-machine run (e89d7d2) lost part 1/4 to this simulator start-up error before any test ran.
- Not run yet; CI configuration only.

# CI 2026-12 — UI tests on four machines (B1) and shorter branch runs (B3 + B4) (pushed to finami-ci-shards as e89d7d2)

CI configuration only; no app code or data changes.

- B1, simulator.yml:
  - the UI tests run on four machines at once (matrix `shard: [1, 2, 3, 4]`, timeout 150 min each). Each machine builds the app itself and runs only its part with `-only-testing`;
  - new Tests/ci-ui-shards.py splits every `func test…()` of UITests/FinamiUITests.swift by weight (lines plus a bonus for OCR, launch performance and the design screenshots). Every test is in exactly one part, a new test is placed automatically; `--check` is also run by Tests/run-regression.sh. Current split: 13 / 14 / 13 / 13;
  - new `ui-gate` job (Linux): all four parts passed with zero failed/skipped, and together they passed at least as many tests as the source has — the same release gate as before, over four parts;
  - the regression tests are a separate job in parallel with the UI tests;
  - the IPA is a separate job after `ui-gate` and `regression`;
  - artifacts: `Finami-Simulator-Results-1…4`, `Finami-Regression-Results`, `Finami-IPA-Build-Log`, `Finami-IPA-Tested` (was one `Finami-Simulator-Results`).
- B3: the regression job runs on manual runs and before every IPA; a branch push relies on Quick Compile, which runs the same `Tests/run-regression.sh`.
- B4, build.yml: a branch push runs the tests without the IPA; a push to main and a manual run still build the tested IPA.
- An IPA is still never built without the regression tests and all UI tests of the same commit.
- Expected time on Intel: about 1–1.5 h to the end instead of about 4 h, if machines are available. Up to 5 macOS machines at once on a push (4 parts + Quick Compile).
- docs/CI-UK.md: the new scheme and how to get an IPA from a branch.
- Checks run: whitespace/indentation of simulator.yml; the CI source assertions of check-build132 / check-storage-recovery still match by text; the split previewed with a Node mirror of ci-ui-shards.py on the real test file (53 tests, 13/14/13/13, equal weights). Not run: Python itself and the workflows; the first push to a separate branch will show the result.
- Risk: high for CI only (new jobs, artifact names, a test order that may now matter). Push to a separate branch first.

# Finami cleanup 2026-12 — unused code removed (pushed to finami-redesign as 3e7e047)

Approved by the owner. No behaviour change: every removed declaration had no reference in Finora, Tests, UITests, FinamiWidgets or WidgetShared.

- Removed:
  - `cardBackground` (FinamiCustomDashboardViews.swift);
  - `FinamiPartnerEditor` (FinamiNextViews.swift; the `savePartnerGroup` command and its tests stay);
  - `IzanamiGlyph` and `AppearanceView.ownHome` (IzanamiFeatures.swift);
  - `Store.hiddenSubscriptionOperationIDs` (FinamiStore.swift; `privacyPolicy.maskedOperations` is the one source);
  - `FinamiHomeMonth.lastDay` (FinamiHomeCore.swift);
  - `FinamiDesign.isExpressive`, `.simplicity`, `.revolution`, `.featured` (FinamiUI.swift; stored raw names are untouched, so migration is unchanged).
- Tests/check-build118.sh: the editors with a conflict guard are now 6 (the partner editor was the seventh).
- Kept on purpose: `reportsShowMonths` and `reportsShowReview` (stored preferences, needed to read older files); framework entry points.
- Checks run: bracket balance, Node port of the B131/B132 source assertions (all pass), a project-wide scan for unused declarations.
- Not run: Tests/*.sh, Xcode compile, UI tests.

# Finami redesign 2026-12, stage 2 — tab sync C1 (H1 · O3 · L2) (pushed to finami-redesign as b49f237)

One month and one account are shared by the tabs. Visual and navigation state only; ledger, transfers, fees, refunds, schedules and schema unchanged.

- Shared state (new Finora/FinamiFocusPeriod.swift):
  - month: `@AppStorage("finami.focus.month")`, stored as "yyyy-MM"; empty means the current month, so a choice of the current month keeps following the calendar. Damaged or out-of-range values mean today. Another month opens on the same day, clamped to its length (31 → 28/29/30).
  - account: the existing `reportsAccount` preference through `Store.focusAccount` / `setFocusAccount`. A removed account means «Усі рахунки»; an unchanged value writes nothing.
  - both are remembered between launches (L2). The QA reset clears the month, so UI tests start on the current month.
- Reports: the month and the account are the shared ones. «Поточний період» and «Повернутися до поточного періоду» set the current month. The annual view still steps by year.
- Category limits («Ліміти категорій»): the shared month.
- Operations (O3):
  - the account filter is the shared account; a line «Рахунок: …» (`qa.operations.sharedAccount`) says which account filters the list;
  - the shared month is used only while «Обмежити період» is on: turning it on fills «Від / До» with that month; a later change of the shared month refills them; dates picked by hand stay until the shared month changes;
  - behaviour change: «Скинути фільтри» also sets the shared account to «Усі рахунки», so Home and Reports show all accounts too.
- Home (H1, all 8 styles):
  - always the current month; the month capsule opens Reports on the current month;
  - the accounts capsule is now a menu: «Усі рахунки» or one account, plus «Відкрити рахунки». It changes the account for Home, Operations and Reports;
  - with one account: the hero shows that account's figure (balance or own funds) with its own privacy; «Витрати / Доходи» with % and «На день» are counted as in Reports for that account and are hidden when the block, all amounts or the account itself are hidden; «Операцій» counts that account's operations, as listed by Operations; the forecast (hero line and fact) is left out because it is for all accounts;
  - payments, budget, the account stack and the feed stay for all accounts.
- Not synced on purpose: the payment calendar (its account filter has «Не визначено» and its own month view), export, the old non-Studio Home and the custom dashboard.
- New test: Tests/check-focus-month.sh (source rules + month store/resolve/clamp/bounds), added to Tests/run-regression.sh.
- Checks run: bracket balance on every changed file; Node port of the B131/B132 source assertions (all pass); the literal greps of the new test against the sources.
- Not run: no bash/python/Swift on this machine, so Tests/*.sh (including the new one) were not executed; no Xcode compile, no UI tests, no simulator screenshots or device checks.
- Risk: moderate. New state on four screens and a changed accounts capsule. Needs a CI run (compile + UI tests) on a separate branch before merging.

# Finami redesign 2026-12, stage 1 — home, payments, account cards, «Дизайн» page (local candidate, not pushed)

Design decisions: docs/FINAMI-REDESIGN-2026-12-UK.md. Visual only; ledger, transfers, fees, refunds, schedules, schema and stored keys unchanged.

- Home (all 8 Studio styles):
  - Hero: «Власні кошти» with «Грудень: d з N днів», the forecast «→ X» (only when the plan is complete and the forecast is not hidden) and a month bar.
    - Hero per style: Класичний card with an accent rule over the title; Orbit and Prism plain (Prism serif); Pulse soft card; Atlas gradient card.
  - «Витрати / Доходи» tiles with % change against the same elapsed part of last month. The % shows only when the comparison matches the tile sums and the block is not hidden.
  - Payment rows 3c (new FinamiPaymentStatusRow):
    - date badge, name, «N з M платежів» (only when exact), segments;
    - amount, and status with a dot (Прострочено / Сьогодні / Завтра / через N днів);
    - hidden amounts show «••••» only in place of the amount.
  - Filter capsules under the title: month → Reports, «Усі рахунки · N» → Accounts (`qa.studio.chip.month`, `qa.studio.chip.accounts`). The «interface · style» caption is gone; `qa.studio.blueprint.<design>` moved to the header.
  - Finance Studio: one facts card (Доступно сьогодні or На день, Операцій, Прогноз), payments block added. The separate forecast card was removed, its value is in the hero.
  - Скло: soft gradient background; cards at 78 % opacity unless Reduce Transparency is on.
  - Card corners per style: 20 / 14 / 26 / 16 / 18 / 28 / 22 / 14.
- Accounts (approved W2 + M1 + N1/N4):
  - Home shows the accounts as a stack: strips with bank dot, name and amount; one whole card in front. A strip brings its card forward; the card opens the account. Accessibility text sizes and the «Компактний рядок» face keep the plain list.
  - New card M1:
    - credit: Доступно, Використано and Ліміт in a grid with a ring of the used limit; the ring steps aside when there is no room;
    - debit and cash: balance and currency.
  - New faces «Сяйво», «Папір» and «Авто за темою» (default: Папір in light, Сяйво in dark). Accent colours are darkened or fall back to the ink to keep 4.5:1.
  - The same faces on Home and Accounts.
  - Hidden amounts: «••••» on strips and in the grid; the ring draws only its track, without a percentage.
  - Behaviour change: an empty `accountCardFace` now means «Авто» instead of the compact row, and a choice of the compact row is stored by name. Accounts that had the compact row chosen show «Авто» until it is chosen again.
  - Legacy faces keep their look; their corner follows the style.
- «Дизайн» page (P3):
  - two family cards with four styles side by side (two columns at large text sizes; no horizontal scrolling, so every option stays on screen for UI tests);
  - the chosen card with the theme switch «Світла / Темна / Авто» (`qa.design.theme`, stored in the existing `mode`);
  - thumbnails follow the chosen theme;
  - applying another style keeps the theme; «Відновити вигляд за дизайном» still resets it.
  - Identifiers `qa.design.option.*`, `qa.design.apply`, `qa.design.chosen`, `qa.design.settings`, `qa.design.resetAppearance` and the screen intro are unchanged.
- New files: Finora/FinamiRedesignParts.swift (month progress, payment count/status, status row, filter chip, month bar), Finora/FinamiWalletCards.swift (colour/contrast helpers, credit figures, limit ring, card M1, wallet stack).
- Checks run:
  - bracket balance on every changed file;
  - Node port of the B131/B132 source assertions (all pass);
  - grep replay of check-architecture-guards (inline masking rules);
  - EOL-insensitive diff against the previous full archive.
- Not run: no bash/python on this machine, so Tests/*.sh were not executed; no Xcode compile, no UI tests, no simulator screenshots or device checks.
- Risk: account-card default and home layout changes. Needs a CI run (compile + UI tests) on a separate branch before merging.
- Not in this stage: Reports (block editor, installments sheet), operation editor, delete sheet with undo, widgets, removal of screen intros, tab synchronisation, removal of unused code (waiting for the owner's choice).

# Finami consistency — revision-keyed caches, one masking path, dead code, id-based UI tests (local candidate, not pushed)

- New Finora/FinamiStamped.swift: a cache value remembers the data revisions it was built from and is rebuilt only when they differ. Store `didSet` now only bumps revisions (operations, accounts ledger/codes, schedules, rules, categories, privacy); the hand-written `cached… = nil` / `.removeAll()` resets are gone. Upcoming payments, rules, forecast, capture index, privacy policy, attention, insights, recurring, category history, ledger index, dashboard/activity/history/report/comparison caches use it. Results unchanged; a stale cache after a missed reset is no longer possible.
- Amount hiding goes through the Store helpers everywhere: inline `hideAmounts == true` reads (search, reports) became `s.accountMasked`, and the inline hidden-subscription checks across homes, payments and subscriptions became `s.paymentMasked`. Three deliberate exceptions (name hiding, the toggle itself, the helper) are marked `finami-privacy-allow`.
- New Tests/check-architecture-guards.sh (run at the end of run-regression.sh) fails on new inline masking checks, on Store caches without revisions and on manual cache resets.
- Removed unused code with no references in app, widgets or tests: CreditAccountRow, FinamiPartnerCalculatorView, FinamiMoneyCard, FinamiDesignPreview, ForecastView. Retired home layouts and their DEBUG fixtures are kept (AGENTS B132, migration and regression tests).
- UI tests find headings and menu rows by accessibility id instead of copy: `qa.upcoming.count` (header of «Усі платежі», now a Section header Text), `qa.smart.installments/export/rules`, `qa.export.amounts`, `qa.home.accounts.metric.count`, `qa.commitments.calculationWarning`, and the existing `qa.b139.intro.paintpalette`. Visible text is unchanged. Navigation-bar titles are still matched by title.
- Checks run: bracket balance on every changed file, Node port of the B131/B132 source checks, grep replay of the new architecture guards (with a positive control). Not compiled with Xcode, no UI tests, simulator or device run yet; needs a CI run on a separate branch before merging.
- Retired home layouts removed at the owner's request: FinamiReferenceHomes, FinamiFlowHomes, FinamiModuleHomes and FinamiClearHome (deleted), the Daily Limit and Wallet homes in FinamiSignatureHomes, FinamiNewHome and the parts only it used in FinamiHomeParts, and two formatters used only there (finamiShare, finamiThousands). About 139 KB of view code. FinamiSignatureHome now always shows FinamiStudioHome; a stored retired name (only possible in QA without migration, or if the migration write fails) opens the nearest Studio design, the same mapping as `adoptNewDesignIfRetired`. Raw design names, the migration table, DEBUG fixtures, widgets and the older docks, thumbnails and palettes are unchanged. The Original/Bento block dashboard (CustomDashboard) is kept: several functional UI tests run on it.
- Tests for that removal: UI tests for the removed homes are gone (testOwnHomeDesigns, testFlowHomeDesigns, testMainTestDesign, testModuleHomeDesigns, testPaymentWithoutRateStaysOnNewHomes; 58 → 53 scenarios). testNewDesignSystem became testRetiredDesignsOpenNearestStudioHome; testWalletCardSelectionPersists became testRetiredWalletMigratesToStudioOrbit; the hidden-amounts and account-visibility tests run on Studio homes. check-build121/122/125/126/127/131/132 and `.github/finami-source-manifest.json` updated; AGENTS.md B132 records the decision. Pure core helpers that only those homes used (FinamiMonthParts, finamiHeat*, finamiDaySpending, finamiReferenceSubscriptionTotals) are kept with their compile tests.
- Not done: moving files into feature folders (needs every test path rewritten and a CI run).

# Finami optimisation — attention cache, shared date styles, smaller AutomationView (local candidate, not pushed)

- Store keeps one cached index of operations that need attention and of operations that need review, rebuilt only when operations change. Home (simple and custom dashboard), Insights and the data-quality screen read it instead of filtering the whole journal on every redraw. The counts and lists are unchanged.
- Reconciliation wizard (FinamiBalanceView): the protected-operation set, which walks the whole journal, was recomputed inside per-operation filters (O(n²)). It is now computed once per value. Account currency and credit lookups use a first-match dictionary instead of a linear search per operation. Same results.
- Data-quality screen: «Можливі доходи» is computed once per redraw instead of twice.
- New Finora/FinamiDateText.swift: one Ukrainian locale and four shared date styles (day, day+time, day+time+seconds, time). 59 inline Date.FormatStyle(... uk_UA) values in 24 view files now use them. The output text is identical. Ranges that test scripts extract with sed were left untouched.
- CaptureReview moved from AutomationView.swift to its own Finora/CaptureReview.swift without changes (AutomationView 66 KB → 51 KB). Tests/check-build129.sh now looks for `compactGrid: true` in the new file. Core files compiled by tests (AutomationCore, FinamiScanCore) and FinamiScan.swift (whose content tests pin) were not split.
- Checks run: bracket balance on every changed file, Node port of the B131/B132 source checks, and manual replay of the B117/B127/B129/B132/check-model file assertions. Not compiled with Xcode yet; needs a CI run (Quick Compile + UI tests) before release.
# Finami redesign — account card faces, Reports overview, CI fix (candidate)

- Account cards: six faces (Компактний рядок, Класична, Кольори банку, Мінімал, Візерунок, Металік), chosen for all accounts (`qa.accounts.face`) or per account (`qa.account.face`, «Як для всіх рахунків» by default). Stored as optional `AccountCardOptions.face` and `AppearancePreferences.accountCardFace`; old databases decode unchanged. Masked accounts show «••••» on every face.
- Reports: overview with expense/income cards and % change against the same elapsed part of the previous period, three stats (per day, operations, days), spending by day with an average line (only when charts are allowed and amounts are not masked), and category change arrows. «Доходи за джерелами» is off by default and can be switched on in report settings. «Найбільші витрати» and «Регулярні й разові» were not added. Insights are cached in Store and reset when operations change.
- Credits screen title is «Кредити», matching the More menu (fixes B130 regression assert «consistent credit title», which was also failing on main).
- UI tests (first full run, 56/58 passed): «Усі платежі» shows «Усього: N» again, matching the home link; testAllUpcomingPaymentsAndArchive matches that header case-insensitively; testAppearanceSheetsSelectionAndPersistence expects the current gallery title «Обери свій стиль» (renamed from «Студія дизайну» in f6b19df).
- CI: pushes run on macos-26-intel; failed steps publish their error and last log lines as annotations.
- Ledger, transfer, privacy policy and schema semantics unchanged. iOS simulator build passed on CI; regression rerun after this fix pending. No simulator screenshots or device checks yet.
# Finami redesign 2×4 — home and dock (candidate, on top of Build 140)

- Palettes for all eight styles: Clarity (A: Класичний, Синій, Скло, Монохром; follows system theme) and Finance Studio (B: Нічний, Корал, Ліс, Бурштин; always dark). Stored style keys unchanged, no migration.
- Home: no charts. Month flow shows income, expense and an overflow-guarded net. Класичний shows capital on an accent card. All four Finance Studio styles share one layout: centred balance, «Усі рахунки», quick actions, short facts (daily limit, next payment, forecast) and operations grouped by day with a day sum. Masking is preserved: a day sum is hidden when amounts or any of that day's operations are masked.
- Dock: a round add button in the middle for both interfaces (`qa.concept.add`). Accounts open from the home header (`qa.studio.accounts.open`).
- BankCore: statement-import date formatters are cached instead of six being created per row. Background polling interval is 15/30 s instead of 6/12 s; the immediate check on activation is unchanged.
- Tests: B131 header/dock assertions and UI-test account navigation updated for the new dock.
- Ledger, schema, import, persistence and privacy policy unchanged. Only source checks (a Node port of the relevant B131/B132 assertions), bracket balance and token contrast (≥ 4.5:1) were run. No Xcode compilation, UI tests, simulator screenshots or device checks yet.

# Build 140 — adaptive interface modernization (candidate)

- More: distinct compact/Clarity/Finance Studio quick-access tiles; reminders and budgets are direct links, selected design is visible. At large text sizes use a single column.
- Accounts, operations, payment rows and gallery: earlier single-column/vertical fallbacks for larger Dynamic Type. Distinguish selected from applied style.
- Reports: adaptive account filter and current-period controls. Budgets: separate actual and actual-plus-positive-planned progress, hidden when aggregate amounts are masked. Adaptive amount rows in budgets and commitments.
- Commitments: one calendar entry with existing aggregate mask. Reminders: expandable inactive list, explicit notification permission state and Ukrainian date editor.
- Financial calculations, schema, notification scheduling, import and workflows unchanged. Source checks added to existing B132 regression. Xcode and visual inspection still required.

# Build 139 — UI reconstruction candidate

- Shared adaptive screen introductions with eight design compositions; list geometry follows the active design. Native forms and existing routes retained.
- Updated accounts, operations (direct actions), reports (paired income/expense), budgets (adaptive amounts), reminders, upcoming payment date filter, installments, subscriptions, calendar, categories, commitments, forecast, More and design studio.
- No financial domain, database schema, import or persistence changes. Legacy design keys remain for migrations.
- This is a source candidate; full Xcode type checking, simulator UI tests and visual acceptance are still required.

# Build 138 — BentoClarity integration candidate

- Based on supplied BentoClarity Final, with its historical balance, refund validation and snapshot optimizations retained. Corrected Swift string interpolation and result-builder placement. Financial modules no longer depend on the design policy.
- Added eight interface profiles, shared form/list row geometry, report and account spacing, metric typography, adaptive panels and menu layouts. Integrated action center links on the Studio home for inbox, upcoming payments and reminders, with privacy guards. Fixed account grid alignment, long operation and budget row layout; updated gallery thumbnails and labels. Existing legacy identifiers remain for migration/QA only.
- Wired safe payment progress and typed bank reconciliation diagnostics. Kept stored schema, previous archive/budget and Apple Pay features. Added regression assertions and a 58th UI scenario for real navigation. No UI tests disabled.
- Linux Swift parsing and selected Foundation and source regressions passed; Xcode compilation, simulator UI tests, screenshot comparison and on-device verification remain mandatory. This is not a completed reconstruction of every screen. No actual user database was modified.

# Build 137 — Studio configuration CI fix (same build number)

- GitHub Actions logs 128646002657 and 128645978020: checked-out commit 478e330e621eb81e1ea159b1f661429eee265a51 compiled for iOS and passed all 13 financial XCTest tests. Regression B131 failed at its direct-write guard for FinamiStudioHome. UI tests and IPA generation were not reached. Both logs report a checkout modification in Finora/FinamiOperations.swift; that file is unchanged in this patch.
- Route the explicit “Увімкнути основні показники” action through Store.enableStudioIndicators(). Keep the same validated persistence path and configuration-only update, preserve privacy and ledger data. No change to the displayed UI or financial logic.
- Retain the original read-only rendering guard and add source assertions for the button-only route and restricted update scope. Local scripts B131 (53 PASS), B132 (92 PASS), B135 (39 PASS) succeeded, and the two changed Swift files parsed. Full regression and iOS CI remain to be run.

# Build 137 — budget page theme CI fix (same build number)

- Logs 128637940319 and 128637970218: simulator test build succeeded and 13/13 ledger XCTest passed; check-build124 failed on the modifier order in FinamiBudgetViews.swift. Keep the day observer and apply finamiPage immediately before navigationTitle. No changes to budget calculations, reminders, financial logic or test gates.
- Both checkouts still report FinamiOperations.swift differs from the baseline; this patch does not replace it. Full Xcode and UI validation of this revision remains pending.

# Build 137 — reminder compilation fix (same build number)

- Both GitHub Actions logs 128635050507 and 128635026606 failed compiling FinamiReminderViews.swift:179 on commit b8a594ea514ff44cadb5342986c68b1eac6e22ed. Break the active-reminder sorting expression into explicit typed steps, retaining next-occurrence ordering, missing-date fallback and stable ID tie-breaking. No scheduling, ledger or database changes.
- Both logs report FinamiOperations.swift differs from their manifest. The targeted patch does not overwrite that file; the FULL is based on the supplied B137 archive, not the divergent GitHub checkout. Repeat Xcode compilation and UI tests before release.

# Build 137 — archive and budget reconciliation candidate

- Permanently remove archived installments, including paid contracts, by a conflict-checked command with a forced snapshot. Preserve bank operations, accounts and all paid records; undo of the removed schedule is no longer possible.
- Split actual net spending from future-dated journal entries for overall and category budgets; keep scheduled-only payments in the cash-flow forecast. Clarify actual net income vs forecast of own funds.
- Add archive/payment-history safety regressions and exact minor-unit budget and forecast examples. Builds on all B136 changes. Xcode and visual verification are still required.

# Build 136 — privacy, reporting and navigation candidate

- Keep own/credit display switches independent for account details and history; retain global and individual privacy rules. Existing ledger values unchanged.
- Reports: rename net to income minus net expense, choose another month/year, compare identical periods correctly, remove timeline and quality sections, one category list, Ukrainian total label. Keep previous-period and elapsed-day semantics.
- Studio gallery: compact active/selected status, eight existing designs in two groups; relocate home and account layout controls, simplify appearance settings, keep presets. Add explicit enable-standard-indicators action preserving hidden amount settings. Home card grid reserves consistent text rows.
- Reminders: direct add/list/next occurrences on Studio home, calendar filter for next actual scheduled occurrence, retain native scheduler and save commands.
- Menu: top build/version and Design entry, consolidated reconciliation, category limits, health explanation and help links. Payment calendar access; default income categories can be restored without overwriting custom ones. Budget progress/remainder presentation. Permanent removal allowed only for archived installments without payment records, with confirmation and snapshot.
- Candidate; not compiled with Xcode or visually verified on iOS. Full redesign and cash forecast verification against the user's live data remain open. B135 capture files unchanged.

# Build 135 — Apple Pay and bank capture recovery (test candidate)

- Preserve the existing numeric App Intents and all parameter identifiers. The reliable text action accepts an optional declared currency, including bare numbers when the currency is supplied, and a strictly anchored amount label. Currency embedded in the amount takes precedence; ambiguous, zero, missing and foreign amounts still require review. No guessing the debited amount or relaxing the general bank parser.
- Add privacy-safe, bounded status codes to distinguish empty, zero, unreadable and unsupported-currency Wallet input. For Auto bank notifications with a card mask but no bank, report the missing bank scope, retain the event and schedule normal processing. Do not guess an account or missing purchase title.
- Show a read-only possible match for amount-less Wallet events against a unique already-recorded bank purchase on the same account and currency, same normalized merchant and within two minutes. Never silently remove or duplicate a purchase. Existing confirmation, persistence, duplicate and privacy safeguards remain in force.
- Setup: replace the numeric Apple Pay action with the reliable text action if the numeric input is missing; retain the per-card account code and map Amount/Merchant. Supply UAH only for hryvnia payments. For PUMB notification Auto, pass Title and Body separately and explicitly set Bank to PUMB; confirm the mask on the intended account. Auto-posting remains opt-in.
- New executable regression suite integrated into CI: 39 PASS lines. Existing B107 capture 83, B108 capture 76, B119 commands 62, Preview102 21, storage recovery 55, 13/13 SwiftPM ledger XCTest, all 144 Swift files syntax parsed. Full regression suite, App Intents compilation/discovery, device input delivery and XCUITest not run here. No schema, ledger, designs or IPA gate changes. Actual missing Wallet amount cannot be reconstructed without an independent bank record.

# Build 134 — Reminder management and UI alignment (test candidate)

- Add direct reminder creation and navigation from the enabled home reminder block, including its empty state. Group reminders by active versus disabled/expired, sort active entries by the next calendar trigger, show system permission and last-observed scheduling status, allow refresh and explicit activation on this iPhone, and confirm deletion. Preserve existing durable save commands, conflict guards, linked payment IDs, local notification sync and privacy. Repeating reminders with a past starting date remain active.
- Align Studio account grid cards within each row; use adaptive amount layouts and allow operation/payment names to wrap. Remove the repeated date column in the journal style. Display monthly/annual chart intervals with calendar day/month units and Ukrainian labels. Use one category list with matching chart colors and retain category navigation and chart selection.
- No financial schema, ledger, balance logic, backup, notification scheduling policy, or IPA gate changes. Build number 134 distinguishes this candidate from 133.
- Local verification: B118 reminder/command suites 80 PASS lines, B131 52, B132–B134 88, design integration 85, storage recovery 55, syntax 144 Swift files, 13/13 SwiftPM ledger XCTest. Source-level assertions are not iOS runtime tests. Xcode compilation, existing UI suite, actual notification delivery and visual/device validation still required. Full eight-design reconstruction is not certified complete.

# Build 133 — True Design Reconstruction, stage 1 (test candidate)

- Introduce differentiated Studio home compositions, surface shapes and typography, including Ivory editorial capital, Orbit central capital and Prism today/next sections. Apply explicit Studio appearance defaults without changing financial data, privacy or account visibility. Keep retired identifiers for migration, not for the production gallery.
- Update design-selection fixtures and source-policy checks. Existing ledger, financial schema and strict IPA gate are unchanged.
- Local checks: B126 2, B127 12, B130 32, B131 52, B132/B133 82, design integration 85, storage recovery 55 PASS lines; 13 Linux SwiftPM ledger XCTest passed. Some extended suites timed out or did not finish. Xcode build, all simulator UI tests, migration on device and comparison with approved reference images remain unverified. The B132 intermittent installment confirmation issue and full secondary-page reconstruction are not certified resolved. Do not treat this candidate as an approved release.

# Build 132 — scoped menu and OCR confirmation CI fix (same build number)

- GitHub Actions log 128463280562, commit 893dfecebbd0576ddc3550771ef5fef9d3f01e33: Xcode 26.6 ARM64 build and financial regressions passed; 55/57 XCUITest passed. Previous account selection and Wallet migration failures passed. New failures: `testHiddenAccountMasksDerivedAmounts` timed out querying the full accessibility tree for `qa.assistant.open`; `testPumbZeroNextPaymentOCR` encountered an invalid accessibility activation point on `qa.scan.confirm.date` before checking its frame. IPA correctly blocked.
- Scope More navigation queries to its existing named scroll view and typed button; reuse geometry-aware scrolling. Reminder creation is a separate destination. Identify the installment review form and scroll it explicitly. For native OCR switches, verify visible geometry, enabled state and current value, tap the trailing switch coordinate and verify the observed value. Recheck both confirmations and require successful save and persistence after relaunch. No automatic confirmation or financial/privacy change.
- Local validation: B126, B127, B131 and B132 source/Swift regression suites passed, including three new source-policy assertions; two Swift files syntax parsed. Full Xcode and XCUITest rerun required. Snapshot timeouts may recur under runner load; no test disabled and no release gate weakened.

# Build 132 — account selection and legacy migration CI fix (same build number)

- GitHub Actions log 128438277267, commit 78ea519a4842701324253593a6c09ab4747359a6: Xcode 26.6 ARM64 build succeeded, 13 financial XCTest and regression steps passed. 55/57 XCUITest passed. `testHomeAccountTemplateAndRightPersist` could not compute a hit point for the count menu option; `testWalletCardSelectionPersists` still expected retired Bank Classic and omitted the explicit QA migration flag. IPA correctly blocked. 40 new Studio screenshots exported in the simulator results artifact.
- Replace the general account template and right-side native menus with existing pushed selection pages, stable identifiers and explicit cancellation. Keep existing preference setters and privacy unchanged. The UI test requires actual selection, live values, cancellation, and visible physical card/count before and after relaunch.
- Explicitly enable production design migration in the DEBUG simulator test after checking both saved Wallet selections, then require Studio Orbit and verify persistence on another launch. No change to production migration policy or retired fixture coverage.
- Local verification Swift 6.2.1: B132 55 checks, B131 52, B126 2, B127 12, design integration 85; both changed Swift files syntax parsed. Full Xcode rerun and inspection of actual exported images are still required. Financial algorithms, workflows, schema and strict IPA gate unchanged.

# Build 132 — Studio refinement, Ukrainian UI and manual full CI

- Correct the B131 screenshot discrepancies: inline navigation for Studio pages, edge-to-edge bottom dock, compact account summary and single-surface list, compact operations actions, report controls/panels, one Ivory quick-action grid, full payment name wrapping. Preserve explicit user layouts, hidden blocks, account visibility and financial actions.
- Only eight Studio designs are selectable (Clarity and Finance Studio). Retired raw names and DEBUG-only simulator fixtures remain decodable; on successful start, old design choices migrate to a new identifier and older saved style presets resolve to a new identifier. Selection preserves independent settings; explicit reset restores visual defaults only.
- Connect Studio account style/density, list/grid/cards, component padding, card template/radius, accent and font preferences to rendering. Respect explicit chart disabling. Localize month/day strings and visible template/style/chart names; Ukrainian app localization metadata, financial import/export formats unchanged.
- Quick Compile runs automatically on source pushes and pull requests; full Simulator and tested IPA remain manual/reusable workflows, runner choice and strict successful-test requirement unchanged.
- Update intentionally superseded gallery assertions, preserve historical fixture tests. Extend the Studio screenshot scenario to capture five pages for all eight layouts, and add B132 checks for migration, appearance reset/roundtrip, privacy, locale and CI routing.
- Local verification: 267 PASS assertions across eight regression suites and 13 financial XCTest (Swift 6.2.1); syntax parse of 49 modified Swift files. No macOS/Xcode run or pixel comparison of B132; see docs/FINAMI-B132-VISUAL-CHECK.md. System-provided controls and remaining secondary layouts require device validation. Financial data model and ledger algorithms unchanged.

# Build 131 — CI regression compatibility fix (same build number)

- GitHub Actions log 128094447520, commit 4b28ae56593d7966edf6d2990f7376536f561abc: ARM64 Xcode 26.6 TEST BUILD SUCCEEDED; 13 financial XCTest passed; regression stopped at check-build126.sh, "appearance rows must not be tapped behind navigation". No XCUITest or IPA step ran.
- Replace the obsolete literal grep with a source-policy check of the existing two-stage geometry/hittability guard, navigation/dock/keyboard exclusion, and mandatory hit checking for appearance callers. No Swift source, financial algorithms, workflow or UI test changed. All 57 UI tests and the strict IPA gate remain.
- Local checks B126/B127/B129/B130/B131 passed on Swift 6.2.1. Three negative mutation checks reject removal of the geometry guard, hit check or enabled default. No repeat Xcode/UI run performed locally.

# Build 131 — CI accessibility fix (same build number)

- GitHub Actions run log 128021455119: Xcode 26.6 ARM64 simulator build and financial regression passed; 54 of 57 XCUITest passed. IPA correctly blocked. `testB131StudioHomes` measured the add button's accessibility frame height at 14 pt; category persistence and installment confirmation tests failed requesting hit points for off-screen elements.
- Give Clarity header add/accounts buttons explicitly rendered 46 × 46 pt surfaces; Finance Studio dock add uses a 48 pt circle and rectangular hit region. Keep the visual series, actions and navigation unchanged. Strengthen the eight-design UI scenario to check both dimensions, actual tap and quick-action presentation.
- Identify the category collection and payment form explicitly. Use viewport-aware scrolling rather than application-wide swipes and querying off-screen hittability. Category persistence requires a real visible text frame both before and after relaunch, not tappability of a static label. Payment confirmation still requires an enabled button, actual tap and persistence after relaunch. All 57 UI scenarios and strict IPA gate retained.
- Local syntax and source-policy checks; Xcode rerun is required to verify accessibility frames and the two viewport fixes. No financial model, ledger, privacy or import changes. ARM/Intel choice and 300-minute timeout retained.

# Build 131 — Clarity & Finance Studio

- Implement eight new selectable home compositions in two series: Ivory Ledger, Nordic Slate, Metro Glass, Ink Balance; Studio Orbit, Studio Pulse, Studio Atlas, Studio Prism. Use the approved ivory/gold and navy/cyan boards as anchors; adapt the other six layouts from the design brief. Real financial values use existing Store and Cash Flow; sample values are gallery-only. Preserve previous designs and Original; no new automatic migration.
- Shared light/dark tokens, studio gallery and preset integration, two dock styles, adaptive account and journal rows, brand grid, grouped More menu, consistent shared surfaces and existing secondary-screen component styles. Preserve user dashboard visibility and collapsed blocks; keep privacy, filters, font and explicit chart switch. Do not change schema, ledger, payment commands, bank import or widget privacy gate. Credit and future-payment progress charts respect privacy and chart setting. Legacy navigation remains available.
- Add B131 regression suite and new UI scenario (57 total). Keep mandatory CI gate, ARM/Intel and 300-minute timeout. Local Swift 6.2.1: B131 48 mixed checks (including 16 palette contrast cases), B129 27, B130 36, design compatibility 85, financial XCTest 13, all selected suites passed. Changed Swift files syntax parsed; source manifest and full/patch ZIP verified. Full Xcode compilation, all UI tests, actual pixel comparison, device layout and performance measurements remain outstanding. Secondary pages use shared styling rather than separate full custom layouts for every preset; see docs/FINAMI-B131-IMPLEMENTATION.md. No signed widget test.

# Build 130 — Functional foundation for the next redesign

- Rename user-visible credit center labels to «Кредити» (More, search, planning, Cash Flow). Preserve the underlying FinamiCreditCenter and its data.
- Interpret the request to synchronize recurring payments as one More entry «Регулярні платежі», which opens existing recurring obligations, with links to subscriptions and discovery. Keep all three data/schedule flows and explicit confirmation. Update the existing recurring-suggestion XCUITest to follow the new route; no tests removed.
- Brand Icons expands from 10 to 44 offline illustrations, with 34 new original monogram image assets (not official logos), stable keys, category grouping and search. Preserve custom images and matching filters; precompute aliases; reject ambiguous multi-brand matches; distinguish Bolt Food and Bolt. Guard photo selection from out-of-order results. No network or accounting use of brands.
- Widgets: standard project.yml does not enable App Groups. Show exact blocker (container, Face ID, global amount privacy, or database availability); allow revoking prior consent even when sharing is paused. Use the same availability policy for writer and settings. Checked widget total; invalidate existing payload on failed write; add redacted timeline entry at snapshot expiry. Existing per-account and subscription exclusions and locked mode remain. System-rendered widgets may update late. Displaying amounts still requires compatible App Groups provisioning for both targets; project-widget-groups.yml is optional and does not grant authorization. No entitlement bypass or disabled lock. Device signing and widget behavior not tested.
- More quick tiles use an adaptive grid with one column at accessibility sizes. The full eight-design replacement is not implemented yet: proposed layouts and acceptance criteria in docs/FINAMI-B131-DESIGN-BRIEF.md. Original and current layouts remain unchanged; no migration.
- Local validation: Swift 6.2.1, B130 (36 mixed Swift/source/asset checks), B129 (27), brand/OCR (28), architecture (26), B126 design source policies (1), financial XCTest (13). All six exit 0. Changed Swift sources parsed; manifest and ZIP verified. No Xcode compilation, real UI tests, signed widget-enabled IPA or on-device performance test in this turn. Keep 56 UI scenarios and strict CI gate, ARM/Intel choice and 300-minute timeout. No database schema or ledger changes.

# Build 129 — Multi-statement reconciliation & compact category picker

- Based on B128 Inbox Category Fix. Preserve the existing tested ledger, import transaction, privacy policy, inbox navigation, Apple Pay retry, financial gates, ARM/Intel selection and 300-minute CI limit.
- BankCenter now accepts up to ten PDF/XLSX files in one selection (30 MB per file, 20,000 rows per file, 30,000 staged rows total). Parse sequentially off the main actor and retain successes when individual files fail. Each statement has an independent account assignment, bank, masked card/IBAN metadata, preliminary historical balance and row count. Reuse the supported PUMB/A-Bank/Privat PDF and OTP XLSX parsers; monobank API remains supported. No new PDF/OCR formats, no account-currency expansion (UAH account movement only). The list is transient; saving a reviewed file does not silently save the others.
- Account identification prefers an unambiguous existing IBAN, otherwise a unique same-bank account covering all known masks without a competing mask. Unknown or shared masks require manual choice; conflicting known accounts/IBAN are blocked. Users may explicitly remember compatible IBAN and masks. Do not guess or silently reassign financial data.
- BankReview now previews bank opening/closing balances, historical Finami before/after, movement and residual differences. Initial date range is inferred from transaction dates and must be confirmed as the actual statement period; comparison uses full calendar days in Europe/Kyiv and native net balance, not available credit. The same proposal builder supplies the preview and the version-checked atomic import. Missing unambiguous rows are preselected; possible duplicates, warnings and unknown posting dates need explicit choice. Existing transactions may be linked without adding movement. Compare native amounts per bank key and flag extra local legs, missing bank totals, rejected rows, posting discrepancies and unresolved rows rather than treating equal totals as proof. No automatic balance anchor, fabricated adjustment or automatic posting before confirmation. Bank posting dates may differ from ledger transaction dates; comparison remains incomplete in those cases. Hide derived results under aggregate privacy. Each successive file is compared with the live ledger; unresolved differences remain visible.
- Category selectors use adaptive compact grids (28pt icon tiles, usually three columns on a phone, full labels and selected indication), preserve search, group names and exact category IDs. Standalone categories share a grid, large accessibility text falls back to rows. Existing account/type pickers stay lists. New/saved inbox category navigation remains the B128 push path; cancellation never changes the draft.
- Rename all visible navigation labels and matching UI assertion from «Майбутні зобов’язання» to «Майбутні платежі». No change to obligation or schedule data.
- Local Swift 6.2.1: 26 B129 Foundation assertions and one source-policy check; check-532 (49), check-611 (22), check-privat (11), check-build99-statement-match (3), check-build93-category-hierarchy (17), check-build127 (12 mixed Swift/source assertions), 13 financial XCTest; all eight selected suites exit 0. Edited/new Swift sources and UI test source syntax parsed. Added B129 suite to CI regression runner. No actual Xcode build, XCUITest, file picker, device performance or real bank statements tested this turn. The 56 existing UI scenarios remain enabled; no schema changes.

# Build 128 — Inbox category navigation

- Owner reports that category selection flashes but does not open from the saved-operation clarification editor. The source has a row-attached sheet inside a modal editor; the new-event path used a system Picker. For these two review paths use a searchable NavigationLink destination inside the existing NavigationStack instead of another sheet. This is a targeted mitigation; the device-specific presentation failure is not yet reproduced in Xcode.
- Preserve the current draft, category identity, category grouping and automatic suggestion; cancellation never writes the selection. Other operation selectors retain their existing sheet path. No ledger, import parsing, privacy policy or database schema changes.
- Extend the existing incoming-event UI scenario to check selection and cancellation; add a saved-operation fixture and scenario for category selection, cancellation, save and persistence after restart (56 UI scenarios). Keep the B127 Runner Choice and 300-minute timeout and the strict IPA gate.
- Local validation: seven edited Swift files parsed; B127 subscription and source-policy suite passed. Xcode build and new UI scenarios remain unverified.



## B127 CI — extended simulator job timeout

- Increase the simulator job limit from 110 to 300 minutes to allow serial XCUITest, diagnostics and tested IPA packaging on slower runners. The reported cancellation is consistent with the prior limit but cannot be attributed conclusively from a screenshot alone.
- Keep selectable ARM64/Intel, Xcode 26.6, existing concurrency behavior and all regression/UI release gates unchanged. No app code or build number changes. Actual hosted execution remains unverified.

## B127 CI — selectable macOS runner

- Manual IPA, Simulator and Quick Compile runs can choose macos-26 (default) or macos-26-intel; Build IPA forwards the selection to the reusable simulator workflow. Push/PR keep macos-26.
- Both build paths explicitly select Xcode 26.6 and log machine architecture; fail clearly if that toolchain is absent.
- No Swift or financial changes, no test or release-gate changes. The Intel runner and actual Xcode execution still require GitHub Actions verification. No automatic retry or guaranteed capacity.

# Build 127 · CI fix — scoped UI viewports and alternate-home verification

- CI run 127448013410, commit `804a10fcd6f1dfccd27ecbd516d512604f0d1c8b`, Xcode 26.6 / Swift 6.3.3: build-for-testing succeeded, financial regression step succeeded (including 13 ledger XCTest), 49/55 XCUITest passed. IPA blocked by exit 65. Appearance sheet persistence, new design system and Wallet selection persistence passed.
- Five failures in Cash Flow, Health Check and operation selection/linking share a confirmed test bug: B126's `revealAppearanceControl` defaulted to `qa.design.settings` even outside Finami Design. Keep the design viewport behavior and route every other caller to its explicitly identified screen or sheet. Add accessibility-only scroll identifiers for those views; account for the keyboard and avoid tapping underneath navigation/dock. The tests retain all original financial and persistence assertions.
- `testAlternateHomeCanBeEnabledAndRestored` tapped «Поточна», but the simple-home summary remained after navigating back. The log does not establish whether the tap was lost or settings/navigation failed. Verify the actual selected segment before leaving, capture diagnostics and retry an unacknowledged tap once (never dismiss an error), then assert that Original is restored both immediately and after a real restart. This is a test-side mitigation/diagnostic, not a proven runtime fix.
- Local Swift 6.2.1: 13 ledger XCTest passed; B126 source policies, B127 five subscription calculation cases, existing display/retry policies and six added UI source checks passed; five edited Swift files passed syntax parse. iOS compilation and XCUITest of this patch remain unverified. All 55 UI scenarios and the strict IPA release gate stay. No changes to Apple Pay, ledger, storage format, appearance settings logic or workflow. Build number stays 127.

# Build 127 — Apple Pay inbox retry and reference-home correctness

- Based on B126 CI Fix, including the viewport and retired Wallet QA fixes. The owner reported missing Apple Pay purchases after an upgrade; no device inbox or Shortcut attempt log was supplied. The B120/B121/B126 capture parser, intent actions, rules version and IzanamiInbox path were unchanged. The device-specific cause and the existence of missing events are not established.
- A current automatic batch postponed by another writer is now shown in the inbox with a warning; no staged operation is published or removed. Stale or cancelled scans still cannot publish. An explicit retry in Automation and Inbox bypasses the failed/idle cache, respecting auto preferences, routing, currency, old-rule and duplicate checks. Retry is disabled during an active scan. The existing 10-minute automatic backoff remains. Clear reasons for disabled auto posting and non-UAH review; uncertain flags cannot auto-post. Invalid Wallet digit grouping (e.g. `1 2 UAH`) requires review instead of becoming 12. No replay of rejected or missing Shortcut calls, no new automatic currency inference, no schema or queue path changes.
- Reference homes: subscription tile adds all unpaid occurrences until the end of the 30-day horizon including overdue dates, keeps UAH and USD subtotals separate, and refuses invalid/overflowed totals. The label explains overdue inclusion. Month flow and Bento net respect both income and expense switches; Bento daily bars respect the no-charts and expense settings; Studio category bars are replaced with text when charts are disabled. Existing aggregate masking remains in force.
- Local Swift 6.2.1: check-build107-capture (83 PASS), check-build108-capture (76 PASS), check-model (22 PASS), check-build127 (5 Swift scenarios plus source-policy check), check-build126 source policies, 13 financial XCTest. Changed Swift sources parsed. Xcode compilation, XCUITest and a real Wallet trigger were not executed for B127.

# Build 126 · CI fix — Appearance viewport and retired Wallet relaunch

- CI run of Build 126 (commit c3fa1dc903928f6ffd44a69e53df9f67bd1e62d0, Xcode 26.6 / Swift 6.3.3): simulator build and regression step passed; 53/55 UI scenarios passed. The IPA was blocked by two failures.
- `testAppearanceSheetsSelectionAndPersistence`: the recorded template row spans y=45.7–119.7 while the navigation bar spans y=62–116. The row's midpoint lies behind navigation, despite `isHittable`. The test now scrolls within the actual unobstructed viewport until the entire row is visible, waits for sheet dismissal, and retains diagnostics on failure instead of retrying an obstructed tap. The sheet scroll view has a stable accessibility identifier. Runtime verification of the fix requires XCUITest.
- `testWalletCardSelectionPersists`: Build 126 migrates Wallet Stack to Bank Classic on a normal restart. A DEBUG simulator-only QA launch argument now retains the retired design without resetting or repopulating the fixture. The test still checks both card selections after real restarts and then restarts without the exception to verify migration to Bank Classic. The production migration remains enabled.
- No changes to financial calculations, storage schema, design appearance, or IPA test gate. Build number remains 126. No UI scenarios removed.

# Build 126 — The designs start over: the eight references of the owner

- As the owner asked, the designs start over, exactly as the references show. Finami Design offers «1. Structured Ledger»: Grid Precision, Ledger Compact, Titanium Mono and Studio Crisp, and «2. Expressive Flow»: Crimson Pulse, Aurora Surface, Bento Analytics and Bank Classic. The stored names are the names of the references.
- Home screens: Grid Precision and Titanium Mono show the balance, the accounts in two columns and the last operations. Ledger Compact has a balance chip with the income and spending of the month and one compact list of accounts and operations. Studio Crisp has the capital with kopiykas, the categories of the month as bars and the journal. Crimson Pulse and Aurora Surface have a coloured balance card with income and spending, «Бюджет» (the free share of the monthly budget) and «Підписки» (subscriptions in the next 30 days), and operations with a dot. Bento Analytics has balance and flow tiles, spending by day, the top category with its share and the next payment. Bank Classic has a bank card with the balance and only the last four digits that Finami stores, «+ Витрата», «+ Дохід» and «Переказ», and operations with their day.
- Every design has the header «Finami» with the month and the eye, and a tab bar with five titled tabs where the chosen one sits in a chip. As in the references, there is no «+» on the bar: operations are added on «Операції», and Bank Classic has its quick buttons. Every page, list, form and sheet gets the background, cards and accent of the design. Titanium Mono, Crimson Pulse and Aurora Surface are dark; the others follow the system and have dark colours too. With large text the tabs become icons and the grids become one column.
- Original stays the default and unchanged, in its own section of the gallery. Every other older design is not offered any more. After a successful start it becomes the nearest new design once, and the person's accent, mode and font stay. For example, Horizon becomes Grid Precision, Bento Focus becomes Bento Analytics, «Ліміт дня» becomes Ledger Compact and Wallet Stack becomes Bank Classic. Older stored names still open.
- «Додаткові стилі» is now the heading of the fine tuning below the gallery: home screen, cards, accent, mode, font and density. It is optional.
- Privacy and data: the home screens only show amounts from the Store. Totals, flows, shares, bars and the budget are hidden together with every other total. Hidden accounts, payments and operations stay hidden. The home screens never write data. Schema: no changes.
- Tests: add `check-build126.sh` for the eight designs, the gallery, the tab bar, Original, the one-time replacement and privacy. `check-build125.sh` now checks that the test design is not offered any more. The gallery scenario expects the eight designs and Original only. A new UI scenario opens every design, its tabs and pages, the quick expense of Bank Classic and the replacement of Horizon, Bento Focus and «Ліміт дня». A QA launch that names an older design keeps it, so the older scenarios still test their screens; `--finami-qa-adopt` turns the replacement on. There are now 55 UI scenarios.
- Known: «Режим» in Finami Design did not open with the first tap in two CI runs of Build 125. The test still tries a second tap and prints the screen as FINAMI-LOST-TAP. The cause is not known yet.
- Verification: no Swift toolchain was available. All Swift files passed the bracket, string and spacing check. The strict source manifest matches. For Build 126, nobody has run Swift compilation, regression scripts, iOS build, XCUITest, visual checks or tests on a device yet.

# Build 125 · CI fix — The appearance sheets test

- CI of Build 125: the app was built, every regression script passed and 53 of 54 UI scenarios passed, the new ones included. `testAppearanceSheetsSelectionAndPersistence` tapped «Режим» right after scrolling, and its sheet did not open. «Акцент» opened its sheet by the same code a moment before. No cause in the app was found.
- The test now waits 5 seconds. If the sheet is not open, it saves the picture `appearance-sheet-missing-<kind>` and taps once more. If the second tap fails too, the test fails as before. The picture shows whether the tap was lost or the sheet does not open.
- A second CI run of Build 125 failed in the same way, so the tap is probably not lost by chance. The test also prints the whole screen to the log as FINAMI-LOST-TAP. A failed test skips the IPA, so the second tap stays until the cause is known.
- Only the UI test, this file and the source manifest change. The build number stays 125.

# Build 125 — A test of the main design

- Add «ТЕСТ ОСНОВНИЙ» to Finami Design, as the owner asked. It is the direction «Ясний» of the main design, for testing. It is not the default: nobody gets it until they apply it, and a person without a chosen design keeps Original. The stored name is `Test Main`.
- The home screen: first how much can be spent today, with the bar of the month and «Витрачено … з …». Without a monthly budget it shows the spending of the month and «Задати бюджет». Then four quick actions: «Витрата», «Дохід», «Переказ» and «Чек». They follow the setting «Швидкі дії на головній». Then «Найближче» with three payments and «Сьогодні» with four operations. The user's other blocks follow below. Over-spending, a limit of the day that is exceeded and planned operations use the same calculation and the same words as «Ліміт дня».
- The design has its own colours, light and dark by the system: a blue accent, white cards and a light grey-blue background. As every design since Build 124, it changes every page. The bottom bar has «Головна», «Операції», «+», «Рахунки» and «Ще». Reports open from the home screen and from «Ще».
- Privacy: if one amount is hidden, the limit, the bar and the totals are hidden too. Payments and operations follow their own hiding, as in «Ліміт дня».
- The gallery has a row «Тест · Основний дизайн» above the two variants. The design is not in «Інші дизайни».
- Schema: no changes.
- Tests: add `check-build125.sh`. It checks that the design exists, has its own home and gallery row, is never the default and hides totals. Its rules were tried by a Python copy: they refuse Build 124 and accept Build 125. Add a UI scenario that opens the design, checks the limit, the payments, the centred «+» and the tabs, and takes pictures of the home screen, «Рахунки» and «Операції». The gallery scenario checks that the test design is visible and not in use. There are now 54 UI scenarios.
- Reports: Builds 123, 124 and 125 have not been run in CI yet. Build 125 contains Build 124.
- Verification: no Swift toolchain was available. All Swift files passed the bracket, string and spacing check. The strict source manifest matches. For Build 125, nobody has run Swift compilation, regression scripts, iOS build, XCUITest or tests on a device yet.

# Build 124 — One design for the whole app, and hidden amounts that come back

- Fix hidden amounts that could not be shown again. If one account or subscription has hidden amounts, every total that contains it is hidden too, because it could be calculated. The eye of «Власні кошти» and «Кредитні кошти» on «Рахунки» was then switched off, so tapping it did nothing. The eyes of blocks on the home screen, of report sections and of an account card were switched off in the same way. An account card also showed an open eye while its amount was hidden by «Власні кошти», and the eye of the app showed an open eye while totals were hidden by an account.
- Now every such eye opens «Приховані суми». It names every reason: the eye of the app, each account, own or credit money, subscriptions, home blocks and report sections. Each one has «Показати», and «Показати всі суми» clears all of them in one save. The eye of the app works as before when it is the only reason. Labels for VoiceOver did not change, and the eyes now also say whether amounts are hidden.
- A design is now a theme of the whole app, as the owner asked. Every page, form, list and sheet gets the background, the colour of rows and cards, the accent and the light or dark mode of the chosen design. The arrangement of elements and the system font do not change. Original and the older designs that look like the system keep exactly their look. `FinamiForm` and `FinamiList` replace all 36 forms and 47 lists, also those written without a space or with data, and the test now finds them too. All 105 pages have the background of the design. Five cards with a fixed system colour now use the colour of the design too.
- Finami Design: the main choice is two variants of four designs, «Варіант 1 · Потік» and «Варіант 2 · Модулі». The other eleven designs, Original included, stay available in «Інші дизайни». Nobody has to change a design that is already used. The text says that a design changes every page.
- Not changed: some pages of Original and of the other older designs, the old `Home` screen that nothing opens, images of brands and the switch that exports amounts. The export switch stays off while some amounts are hidden, as before.
- Schema: no changes. «Показати всі суми» writes the database once, with the visibility settings of accounts, blocks and preferences together.
- Tests: add `check-build124.sh` with rules for the theme and the eyes. They were checked by hand: they refuse Build 123 in every rule and accept Build 124. Add a UI scenario that hides one account, opens the reasons from «Власні кошти», shows all amounts again in a «Потік» design and in Original, and then checks the eye of the app. The gallery scenario now expects the two variants first. There are now 53 UI scenarios.
- Reports: Build 123 has not been run in CI yet, and Build 124 is built on it.
- Verification: no Swift toolchain was available. All 142 Swift files passed the bracket, string and spacing check. There are still six known incomplete code blocks in the tests. The strict source manifest matches. For Build 124, nobody has run Swift compilation, regression scripts, iOS build, XCUITest, visual checks or tests on a device yet. How every page looks in each design has not been seen.

# Build 123 — The chart of «Горизонт»

- Fix the missing chart of «Горизонт» and the missing «Наприкінці дня…» of «Маршрут». `FinamiTimelineLoader` read its history only in a closure that runs inside `FinamiCashLoader`, and only after the forecast was ready. SwiftUI updates a view only for state that was read before. If the history was ready first, nothing had read it, so the screen stayed without it until something else changed. `body` now reads the history itself and passes it to the closure. The calculations are not changed.
- The chart is now an image for VoiceOver, with the same description.
- Other screens with these loaders were checked. They do not own a result that arrives separately. The chosen day of «Теплова карта» is read when the screen is first drawn, so it is not affected.
- Tests: a new source rule in `check-build122.sh` does not allow this again. If the chart is missing, the UI test names the state of the forecast and the history and takes a screenshot. The test of «Теплова карта» now always chooses another day: the CI run was on the 1st of December, so its tap on the 1st changed nothing. There are still 52 UI scenarios.
- Reports: GitHub Actions built Build 122 with the CI test fix (commit `088e10c`, Xcode 26.6, Swift 6.3.3). It passed 13 XCTests and all regression scripts, including `check-build117.sh`–`check-build122.sh` (2119 PASS lines), and 51 of 52 UI scenarios. Only `testFlowHomeDesigns` failed, because the chart of «Горизонт» did not appear within 15 seconds. It stopped there, so its checks of «Маршрут», «Склад місяця» and «Смуги» did not run, but other scenarios opened these screens. With hidden amounts, the check that there is no chart could not prove anything while the chart never appeared. The saved data of `testWalletCardSelectionPersists` and the tests of the CI test fix are now confirmed. The job took almost 82 minutes without the IPA, so the old limit of 80 minutes would have stopped it.
- The cause of the missing chart comes from reading the code. The log agrees with it but cannot prove it, because it has no state of the screen. The next CI run has to confirm the fix.
- Not changed: the shared snapshot for home screens is now planned for Build 124. `Finora/Contents.json` was still in commit `088e10c`. The owner says that it has been deleted, and the log of a later commit can confirm this.
- Schema: no changes.
- Verification: no Swift toolchain was available. A small model of the SwiftUI rule shows the missing chart in Build 122 when the history is ready first. In Build 123 the chart appears in both orders. It is a model of the rule, not SwiftUI. The new source rule was checked by hand: it refuses Build 122 and accepts Build 123. The models of Build 121 (35 787 checks) and 122 (199 034 checks) still pass. All 140 Swift files passed the bracket, string and spacing check. There are still six known incomplete code blocks in the tests. The strict source manifest matches. For Build 123, nobody has run Swift compilation, regression scripts, iOS build, XCUITest, visual checks or tests on a device yet.

## Build 122 — CI test fix

- CI commit `5ad9bc3`: Xcode 26.6 / Swift 6.3.3 built Build 122, including all code of Build 121. The widget packaging and 13 XCTests passed. The regression stopped at «the person wins again» in `check-build117.sh`, after 1782 PASS lines. The scripts `check-build118.sh`–`check-build122.sh`, the XCUITest and the IPA were not started. So this run says nothing about them. The new files have no warnings about slow expressions.
- The app is not changed, only its tests, so this is still Build 122. The failed test has not changed since Build 120, and it passed in both runs there.
- The test depended on time in two places, and either of them could be the cause. The log has no values, so it does not say which one it was. First, an automatic copy needed 0.2 s, and a person's command came after a pause of 0.1 s. A longer pause changes their order. Then the automatic save is already being written, the command waits, and both changes are saved. This is also correct, but the test accepted only one order. Second, after a test with a held file, the next save came after a pause of 0.1 s, whether the file was free or not.
- Now the test stops the preparation of a copy itself and continues it after the change of the person, in all five places. It also waits until a held file is really free. A new check covers the other correct order: a command that comes while an automatic copy is being written waits, and both changes are kept. A failed check of two saves now shows its values. Tests that only check the result after a pause were not changed.
- Simplify three long expressions in `check-build122.sh`. No check was removed.
- Verification: no Swift toolchain was available. An independent model of the saving code, as it was read, tried all 297 orders of an automatic save and one, two or three commands. No order lost or repeated anything. Without one or all of the checks in that code, the model did find lost data. All compiled files and names of `check-build121.sh` and `check-build122.sh` were checked: no file is missing, and no name is declared twice. This is not a compilation. There are still six known incomplete code blocks in the tests. The strict source manifest matches. The changed tests need a new CI run.

# Build 122 — Complete payments, private titles and honest history

- Fix payments without an exchange rate. Cash Flow counts them as unknown, but the new home screens took their list from its events, so these payments disappeared. It was not only «Мозаїка» and «Рівні»: «Горизонт», «Маршрут», «Теплова карта» and «Зараз і потім» lost them too, and could say «Без платежів», «Нічого не заплановано» or 0 ₴. Now they stay in the list in their own currency, and the total has every currency, for example 300 ₴ and 20 USD, with a note. No balance is shown on or after the day of such a payment. The line of «Горизонт» does not continue into an incomplete forecast. Build 121 only described the missing note for two screens instead of fixing it.
- The forecast names payments without a rate separately from accounts and recorded operations without a rate. Cash Flow has two new fields for this. It also checks the journal before the rate, so a recorded payment without a rate is not shown as a future one. Its own results have not changed, and the cautious forecast still knows about such a payment.
- Fix missing dates. With hidden amounts, during an update or without a forecast, the new screens used only the nearest date of every payment, so later dates of a weekly payment were missing. `homeSchedule` now always starts from `duePayments`, the list that the rest of the app uses. If a schedule cannot be calculated, the screens say so and never say that there are no payments. Without a forecast, a payment that is also in the journal can be shown twice, because only the forecast compares them.
- Fix «Теплова карта»: today can now show both operations and payments, and later days also show recorded operations. Before, a day could be marked as planned without showing what was planned.
- Fix indirect information about hidden amounts on the new screens. The titles «Бюджет перевищено», «Із запланованим не вистачить» and «Витрачено більше, ніж отримано» depended on hidden values. They are now neutral. «Склад місяця» shows no categories, because their order, and which of them are above «Решта», also say something. The remainder, the parts of the month, daily spending and own money today are no longer calculated for hidden amounts.
- Fix the same order of categories in two older blocks: `DashboardTile`, also used by Original, and `FinamiConceptDashboard`. With hidden amounts they show the sentence that `Breakdown` already had. This is an intentional safety change of Original. Other texts about overspending were checked. They already follow privacy, except for one in `Home`, an old screen that nothing opens. It was not changed.
- Fix incomplete history. A dollar account that is empty today can have had money earlier this month. Without a rate, it was left out of the earlier days without a word. «Горизонт» now draws no line and «Маршрут» shows no «Наприкінці дня…» for such a history, and both say why. With a rate, they say that earlier days use the current one. The past and the forecast can be incomplete separately.
- Fix answers about grouped transfers. `FinamiSimilarRecord` compared only the keys of bank parts, so 40 and 60 looked the same as 50 and 50. It now compares the amount, dates, note, bank, original amount and currency of every part, and the posting date of the operation. The order of parts and their import do not matter. Linking a recorded operation already compared all of it.
- Fix identifiers on «Склад місяця». A category could be called `rest` or `left` and share the identifier of another part. Every kind of part now has its own prefix.
- Optimization: the balance for today is taken from the ledger index without another pass if an account has nothing dated later. Otherwise only the history of that account is read. The index itself is still built on the main thread when it is needed, as before. The speed was not measured. Payments are found by their exact identifier instead of by the beginning of a text.
- Not changed: there is no shared snapshot for all home screens yet. It is planned for after the first successful CI run. Pictures in the gallery, VoiceOver and large text still need measurements or checks in a simulator or on a device.
- Schema: no changes.
- Tests: add `check-build122.sh` with payments without a rate, recorded ones, all dates of weekly payments, totals in several currencies, both kinds of missing values, incomplete history, 1600 balances compared with the exact calculation, hidden budget titles, difficult category names and every field of bank parts, also with a real command. It also has four rules for the source. `check-build121.sh` follows the changed fields. UI scenarios check all eight new screens with hidden amounts and too much spending, first with visible amounts on two of them, as well as two older designs and a payment without a rate on six screens. There are now 52 UI scenarios.
- Reports: the review of Build 121 reports its own Swift test of grouped parts. Its other four findings come from reading the code. All five were confirmed by reading the code here, and four of them were wider than described. The missing dates and today's panel of «Теплова карта» were found while checking them. The text that was received has no sections 1–4.
- Verification: no Swift toolchain was available. An independent Python model made 199 034 checks with the same total in repeated runs. It also found eight old mistakes when their rules were used. These results are not a part of the number. The model also showed that one condition of the new fast balance was not needed, so it was removed. The model of Build 121 still passes 35 787 checks, including the contrast. These are models of the rules, not of the Swift code or screens. All 140 Swift files passed the bracket, string and spacing check. There are still six known incomplete code blocks in the tests. The four source rules were also checked by hand and pass. The strict source manifest matches. No CI result of Build 121 or 122 is known. For Build 122, nobody has run Swift compilation, regression scripts, iOS build, XCUITest, visual checks or tests on a device yet.

# Build 121 — Eight new home screens and the audit of Build 120

- Add eight designs with their own home screens, in two sets that the owner has approved as mockups. «Потік» is light and is read from top to bottom: «Горизонт», «Маршрут», «Склад місяця» and «Смуги». «Модулі» is dark and shows blocks together: «Мозаїка», «Теплова карта», «Рівні» and «Зараз і потім». They are two new rows of the gallery. All eleven earlier designs and their lists are unchanged.
- «Потік» has four tabs around a centred "+". Reports open from the home screen and from «Ще». «Модулі» have a wide button above five tabs. If the titles do not fit, icons replace them.
- Every new screen has a light and a dark palette, and the saved mode still decides. With accessibility text sizes, columns become rows. Other enabled blocks follow below. Unlike the mockups, every screen also has a top row with the day, hiding of amounts and the menu, and uses system fonts.
- Balances of one day: «Горизонт», «Маршрут» and «Зараз і потім» use own money at the end of today. Operations with a later date change it only on their own days, so a salary in December is not money on the 30th of November. If the sum on the account cards is different, it is shown on its own line. Cards, totals and the other new designs still include later operations, as the owner has decided.
- The forecast until the end of the month is Cash Flow without daily spending and expected income. It therefore has the same dates, missed payments, conversion and protection from counting a payment twice. An old result is never shown. If a schedule cannot be calculated, there is no balance. The screens say that daily spending is not included and name missing currency values. Only «Мозаїка» and «Рівні» show a sum of payments without this note.
- Daily balances for «Горизонт» and «Маршрут» are calculated outside the main thread with at most two passes through the history of every account. They follow the same rules as `balanceAt`, also for transfers, bank parts and control balances.
- Privacy: totals are hidden together by the existing rule. With hidden totals or without charts, nothing is drawn in proportion: no lines, bars, columns or shades. Payments and operations keep their own privacy. «Склад місяця» shows income only if income is switched on, and has a button for it. Credit is always named and shown apart from own money. Its used part follows the chosen card fields.
- «Теплова карта»: the limits between colours follow the usual day of the month and are rounded. A day opens its operations or what is planned for it. Calendar days are buttons at least 44 points high.
- Include the two fixes of Build 120 that were made and sent by the owner, without changes: `tabIndex` in `FinamiTabStacks.swift`, and the saved test data for `testWalletCardSelectionPersists`.
- Fix answers about similar records. `sourceLabel` is the same for statements of all banks, so a change of the bank was not noticed. `FinamiSimilarRecord` now also compares the bank, its identifiers, statement account, contract, fee, capture source and grouped parts.
- Fix a payment that was renamed after its form was opened: a new operation got the old name. The command now compares the name too. The payment details always show the saved payment, so it can be renamed and paid there. The confirmation keeps an unchanged copy of what was on the screen when it opened.
- Fix the benchmark. `try?` also measured commands that failed. Both commands now have to give the right result before they are measured, and an error stops the benchmark.
- Not changed: if a service list cannot be written and the process ends, a mark can still be lost. This needs a working disk, and the limit is described in Build 120.
- CI: raise the limit of the simulator job from 80 to 110 minutes. The two failed runs took 67–68 minutes without the IPA, and three UI scenarios are new. This is only a limit. The logs also report `Finora/Contents.json` in the repository. It is not a part of the project and can be deleted there.
- Schema: no changes. The eight designs have new names in the existing setting. Builds before 121 do not know these names and show Original instead.
- Tests: add `check-build121.sh` with 2160 daily balances compared with the ledger, the numbers of the mockups, later, missed and repeated payments, unknown currencies, colour limits, parts of a month, eight bank fields and renamed payments. Add UI scenarios for both sets and for hidden amounts. The gallery scenario also checks all new designs. There are now 50 UI scenarios.
- Reports: GitHub Actions built Build 120 with the `tabIndex` fix (commit `b4d493c`, Xcode 26.6, Swift 6.3.3). It passed 13 XCTests and all regression scripts (2010 PASS lines), and 46 of 47 UI scenarios. Two runs of the same commit failed only in `testWalletCardSelectionPersists`. They do not contain the fix of its test data, so this fix is not confirmed by CI yet. The owner reports a local run of its storage test. The same logs name slow expressions in older files. They are only warnings and were not changed here.
- Verification: no Swift toolchain was available here. An independent Python model made 35 787 checks with the same total in repeated runs. It covers daily balances, the numbers of the mockups, colour limits, parts of a month and the contrast of all new colours read from the source (at least 5.0:1). It is a model of the rules, not of the Swift code or screens. All 140 Swift files passed the bracket, string and spacing check. There are still six known incomplete code blocks in the tests. The strict source manifest matches. For Build 121, nobody has run Swift compilation, regression scripts, iOS build, XCUITest, visual checks or tests on a device yet.

## Build 120 — QA Wallet relaunch fix (after CompileFix)

- CI commit `b4d493c6a8f8c322fc858964e19a60f96b52a834`: Xcode 26.6 / Swift 6.3.3 simulator build succeeded, widget packaging and financial regression/encryption step passed (13 XCTest, 2010 PASS log lines), XCUITest 46/47. `testWalletCardSelectionPersists` failed after relaunch; release gate correctly withheld the unsigned IPA.
- Fix the synthetic fixture lifecycle: QA fixtures were populated only in memory when the QA ledger was absent. Wallet selection uses AppStorage and does not write the ledger, so the next launch without fixture arguments could lose the Wallet design and accounts. After validation and refund-link synchronization, create the missing QA-only database atomically under the existing disk lock. Do not overwrite an existing file. Both the call and implementation are DEBUG/simulator-only, gated by `--finami-qa` and the `FinamiUITestData` directory. Production data, schema, financial logic and Wallet UI are unchanged.
- Strengthen the existing UI test: verify Wallet still exists after relaunch, check selected cash account, select the other account and verify after a second relaunch. No test skipped and no release-gate change.
- Local verification: actual startup/storage harness 11 PASS, including three new fixture-persistence checks (real storage method and model fixtures); syntax parse of three changed Swift files. The updated XCUITest and IPA still require CI; the preceding successful iOS compilation is for the prior CompileFix commit.

## Build 120 — CI compatibility fix

- Rename `FinamiTabStackProbe.tab` to `tabIndex`. Xcode 26.6 (Swift 6.3.3) rejects the private Int property because UIViewController already declares `tab: UITab?`. Keep the initializer argument, navigation registration and behavior unchanged.
- Local verification: Swift 6.2.1 on Linux: check-build120 (55 PASS), check-build119 (62 PASS), check-build118 (80 PASS), check-build117 (89 PASS), SwiftPM XCTest (13 passed), syntax parse of FinamiTabStacks.swift. Full Xcode compilation and UI/device tests still require a new CI run.

# Build 120 — Balances at one moment, complete answers and reliable lists

- Fix the correction of a balance from a screenshot for accounts without a control balance. Operations with a later date were part of the new opening balance. With 800 in the bank today and an expense of 70 tomorrow, Finami got 870 today. The correction now uses the journal up to the moment of the correction: 800 today and 730 tomorrow. The screen compares the balance at the same moment, and shows the balance with later operations on its own line. The account editor had the same mistake: the suggested amount for a reconciliation included later operations. Account cards still include later operations, as before.
- Fix answers about similar records. «Це окрема оплата» and «Це інша, окрема покупка» kept only identifiers, so an answer was still valid after the operation had changed. Now `FinamiSimilarRecord` keeps the account, amounts, currencies, date, type, source and seller, or the category if there is no seller. A changed record switches the answer off, and the command checks it again. The seller keeps every word, because the usual rule for names leaves out cities and words such as «оплата». Only capital letters and spaces do not matter. Recorded payments are compared in the same way.
- Fix linking a recorded operation to a payment. The request keeps the complete operation as it was chosen, and the command compares all of its fields, as the editors do. If it changes on the screen, it has to be chosen again.
- Fix removed records that came back. The database cannot tell a new record from one that was removed before its editor opened. Now every screen says `.new` or `.saved`, in all 46 calls of the seven editors, and the code does not compile without it. A missing `.saved` record is a removed one and cannot be saved.
- Fix errors of the service lists (marks of unfinished changes and reminders that wait for notifications). A damaged file was read as an empty list, and failed writes were ignored. A file that cannot be read is now kept aside and not overwritten. If it was the list of marks, Finami says that it is not known whether the last change was saved. This also works if the first launch is in the background. A failed write never stops a financial change. It is shown once for marks and in Health Check for both lists, and the next successful write saves all items. If the process ends before that, the file can be older: a mark can be missing, or a written change can be named as missing.
- After a damaged list of reminders, every reminder with a scheduled notification on this iPhone is compared with the database. Changed ones are set again, and notifications of removed ones are cleared. Nothing new is scheduled by this.
- Add «Встановити сповіщення на цьому iPhone» to the reminders, for example after a copy is restored. Only this button sets all reminders on another iPhone.
- Fix privacy on the screenshot correction screen. «Новий чистий баланс» ignored the privacy of its account. Now one function shows all calculated amounts there. The preview of grouped reconciliation was checked and already hides all its numbers.
- Queue: at most 50 commands can wait. One more is refused with a message and leaves no mark. While a screen is saving, it shows how many commands are waiting. Health Check also shows failed or damaged lists, waiting commands and waiting reminders.
- Optimization: the index of similar operations in the inbox is kept until the financial data changes. Before, the review screen built it from the whole journal every time it was drawn, also while typing. Payment screens already use a kept index. Confirming a payment makes one pass through the journal outside the main thread, and an index for a single use would need a pass too, so none was added. The speed was not measured.
- Add `Tests/benchmark-large-database.sh` for 10 000, 50 000 and 100 000 operations. It runs on a Mac, has no limits and is not part of the regression. The opening speed of SwiftUI screens needs Xcode Instruments or a device and is still not measured.
- Not changed: fields changed in two places are not merged, and about 55 other direct changes are still refused while another save is running.
- Schema: no changes. A damaged service list can get a second file with `.damaged` at the end. It also stays only on this iPhone.
- Tests: add `check-build120.sh` with the four reported scenarios, every kind of change, all seven editors, damaged files and failed writes. `check-build117.sh` also covers the limit of the queue and damaged marks with the code of `Store`. Other tests use the new modes and records. There are still 47 UI scenarios, and none covers these changes.
- Reports: the review of Build 119 reports its own Swift tests of balances, changed similar operations, a changed chosen operation and a removed record. All four confirmed mistakes. They do not confirm the fixes of Build 120. The tests and the model of Build 119 missed the first three because they had no later operation before a correction and no changed record.
- Verification: no Swift toolchain was available. An independent Python model made 3658 checks of balances, answers, editors, service lists and reminders. It found the mistake in six old or wrong rules, and their checks are not part of this number. It is a simple model of the rules, not of the Swift code, files or screens. The number of checks reported for Build 119 (6131) also included checks of wrong designs and changes slightly between runs, for example to 6127. Its results did not change. The model of Build 118 still passes 1 234 096 checks. All 135 Swift files passed the bracket, string and spacing check, and so did the code of `Store` assembled as in its tests. There are still six known incomplete code blocks in the tests. None of the changed tests or the benchmark were run. The strict source manifest matches. Swift compilation, regression scripts, iOS build, XCUITest, visual checks and device behavior have not been run for Build 120. No full iOS build of Build 109–119 has been reported.

# Build 119 — Payments, inbox and balances as commands

- Confirming a payment, linking an operation to a payment and undoing a payment are typed commands now. They no longer show that the database is busy: they wait for another save, and everything is checked with the newest data when their turn comes. This includes the payment as it was shown, with its period and schedule, similar operations, the account, its currency and the newest rate. The schedule, operation, history and reminders still change together. The same request can never be recorded twice.
- Fix silence after a failed payment. If the next date or the schedule could not be calculated, the old code wrote the database without any change and showed no reason. Such a payment is now refused with a message.
- Fix «Це окрема оплата» and «Це інша, окрема покупка». The switch used to accept every similar operation, also one that came after the decision, for example from Apple Pay. Now it accepts only the similar operations and recorded payments that were on the screen. It switches itself off when another one appears, and the command checks them once more. The review of an event shows all similar operations, not only five. With hidden amounts, their details stay hidden, as before.
- Answers from the inbox are commands too: saving, dismissing and the one-tap answer. An event leaves the queue only after its answer is on the disk. A second tap does not become a second answer. If the event is already recorded or dismissed, its account has changed, or the same message was handled in the meantime, the answer is refused with a message. Before, an event that was already recorded could look dismissed. A one-tap answer must still be the same suggestion when its turn comes, but a higher number of confirmations does not stop it.
- Fix «Скоригувати залишок» from a screenshot. An account with a control balance did not change at all, because only its opening balance was changed, and such an account does not use it. Now its control balance is set to the current moment, and the screen says so. Other accounts work as before. Saving a control balance and this correction are commands. They compare only this account, and the balance is calculated with the newest journal, so an unrelated change no longer stops them.
- Restoring an installment from the archive and adding an exchange with its fee are commands too. Typed commands are now used in 25 places.
- Not changed on purpose: about 55 other direct changes are still refused while another save is running. They include imports, batch and category changes, grouped reconciliation, links of refunds, the Cash Flow scenario, settings and switches. Some replace data with an older copy and must never wait. Others have to work at once. Fields changed in two places are still not merged.
- Moved without changes to files that need no screen: the rule for old drafts (`FinamiEditConflict.swift`), unpaid payments (`FinamiPaymentPlan.swift`), the rules of the inbox (`FinamiCaptureCore.swift`) and the choice of a category (`FinamiCategoryRule.swift`). A comparison with Build 118 found only replaced lines missing. No file was removed.
- Schema: no changes.
- Tests: add `check-build119.sh`. It uses the real financial models for payments, undo, similar operations, answers from the inbox, suggestions, the archive, balances and an exchange. All payment checks of `check-51.sh` are still there and now use the new payment rules. `check-model.sh` also covers a waiting answer and a second tap. There are still 47 UI scenarios, and none covers the new waiting or the new switches.
- Verification: no Swift toolchain was available. An independent Python model went through similar operations that arrive at any moment, repeated taps, payments and undo from old screens, and balances with every order of operations: 6131 checks. It found the problem in four wrong designs: the old switch, a check only when the button is pressed, an answer for every tap, and a payment without its check. It also showed the mistake of the old screenshot correction. The model of Build 118 still passes 1 234 096 checks of saving and reminders. The models do not cover Swift tasks, screens, iOS or speed. All 134 Swift files passed the bracket, string and spacing check. There are still six known incomplete code blocks in the tests. None of these tests were run. The strict source manifest matches. Swift compilation, regression scripts, iOS build, XCUITest, visual checks and device behavior have not been run for Build 119. No full iOS build of Build 109–118 has been reported.

# Build 118 — Old drafts, waiting commands and reminders

- Fix old drafts. The editors of subscriptions, accounts, contracts, operations, reminders, USDT records and partner groups now use one rule, `FinamiEditConflictGuard`. It compares all fields of this one record with the values that the editor was given, never the whole database. A newer record is not overwritten, and a removed one does not come back. This also applies to removing a record. Before, only some fields of a contract were compared, and most editors compared nothing: moving the next payment to January and then saving an old draft moved it back to December. Linking an operation to a payment checks its draft too.
- Add typed commands (`FinamiCommand`) for saving and removing these records, 18 places in total. A command has its own records and never a copy of the database, so it is the only change that can wait for another save. Commands run in the order of their buttons. Each one is checked with the newest data, outside the main thread, in the same step in which it is applied. The result of a save comes before the next command starts. The same command can never be applied twice, and an automatic save gives way to waiting commands.
- A command also checks what it depends on. The amounts of an operation are valid only for the currencies of its accounts. The opening balance of a reconciled account is calculated with the newest journal. A payment entered in a contract needs its UAH account: before, this operation was skipped without a message. A new reminder needs its payment, a USDT sale needs its receipts and balance, and a partner group needs its contracts.
- Not changed on purpose: every other change is still refused with a message while another save is running, and it never waits. These are about 70 places, including confirming a payment, imports, the Cash Flow scenario and settings. Some of them replace data with an older copy. Fields changed in two places are not merged: the second save is refused.
- Fix reminders and notifications. The database decides, and `FinamiReminderSync` is the only code that sets or removes notifications of saved reminders. Every write uses it, so it also covers imports, payments, undo, archiving and removed records. A reminder is on a list on this iPhone before its change is written, and it leaves the list only when both places match. After a failure, another change or the end of the process, Finami tries again after the launch and each return to the app, without questions or messages. A failed notification no longer changes the saved reminder. Before, after an installment import, this second change could be refused and leave an active reminder without a notification. The reminder editor now checks the permission and the date, saves the reminder and only then sets its notifications. A failure is shown once.
- After a copy is restored, reminders that were already on this iPhone get the right notifications, and those of removed reminders are cleared. Before, the old ones could still come. Reminders from another iPhone are still not scheduled until they are opened and saved.
- Automatic payments: finding the account, the index of the whole journal, the categories and the new copy are now prepared outside the main thread. If the queue and the database have not changed and there is nothing to save, the index is not built again. Before, one suspicious payment rebuilt it every few seconds. The category is looked up only for an event that passed all other checks.
- Finishing a save is not promised any more. iOS can end the process at any moment, and closing the app in the app switcher ends it too. The file still has either the complete old or the complete new data. Changes started by a person, including waiting commands, have a mark on this iPhone until they end. If a change is missing after the next launch, Finami says so when it is on the screen. Statement imports and changes written at once have no mark. Automatic payments need none, because they stay in their queue.
- The editor of operations changes only a copy while saving, so a failed save leaves its fields as they were.
- Schema: no changes. Two small files with random identifiers, `FinamiUnfinishedSaves.json` and `FinamiReminderSync.json`, stay on this iPhone and are not part of copies or exports.
- Tests: add `check-build118.sh`. It uses the real financial models for every command, and the real reminder code with a failure in each step, changes on other screens and the end of the process after each step. `check-build117.sh` now also checks the order of commands, results, failures and marks with the code of `Store` and real files. `check-model.sh` covers the new background preparation. The reminder test of Build 116 was removed with its design. There are still 47 UI scenarios, and none covers a conflict, a waiting command or a missing change.
- Verification: no Swift toolchain was available. An independent Python model went through every order of the steps, with failures and the end of the process in any state: 701 741 states and 1 234 096 checks. No old draft replaced a newer record, commands kept their order, nothing that looked saved was lost, and the marks named every missing change and never a written one. After the next launch, reminders and notifications matched. The model also found the problem in five wrong designs: a command without its check, a mark removed too late, no comparison after setting a notification, no hold during a write and a list filled after the write. The models of Builds 115–117 still pass, but they keep the rules of their builds, so Build 116 still describes the replaced order of saving reminders. The models do not cover the launch in the background, Swift tasks, iOS notifications, screens or speed, and the speed was not measured. All Swift files passed the bracket, string and spacing check, and so did the code of `Store` assembled as in its tests. There are still six known incomplete code blocks in the tests. None of these tests were run. The strict source manifest matches. Swift compilation, regression scripts, iOS build, XCUITest, visual checks and device behavior have not been run for Build 118. No full iOS build of Build 109–117 has been reported.

# Build 117 — Saving outside the main thread

- Saving in the background still follows one rule: data never looks saved before it is on the disk. The complete check, the encoding, the local copy and the file replacement run outside the main thread, and only then does the result become visible.
- A save started by a person applies the change to a copy in the same moment and reserves the whole database until the end. Before, the database was reserved only while the file was being replaced, so another change during the check could make the save fail. Any other change is now refused with a message and can be repeated. The save finishes even if its screen is closed.
- There is no queue on purpose. Some changes replace a part of the database, or all of it, with a copy that was read earlier. If such a change waited for its turn, it would remove newer data. A model of this design confirms the loss.
- Automatic payments are now checked and saved in the background. If a person changes something while the batch is being prepared, the person wins. The batch is dropped without a message and tried again at the next check. The database is reserved only while the file is being replaced. Events leave the queue only after they are on the disk, also if the task was cancelled in the meantime. A real failure is still shown and pauses the next attempt, as before. Opening the inbox no longer starts a second check of the same queue.
- Also moved to the background: deleting an operation, saving a contract, a subscription or an account, deleting a contract in its editor, importing operations or an installment from a screenshot, and removing an imported bank batch. Saving an operation was already there. Their fields, and the back button where there is one, are disabled until the end.
- iOS is asked for time to finish a save after the app is closed (`FinamiSaveTime`), also for statement imports. The file is replaced at once, so even without this time either the whole old version or the whole new one remains.
- Fix repeated attempts. The contract editor changed its data before saving. If a payment was entered there and saving failed, every next attempt moved the next date by one more period. The contract and account editors now change only a copy.
- Not moved: confirming a payment, manual confirmation of captured payments, reminders, the Cash Flow scenario, settings, restoring and other small changes. Confirming a payment changes the schedule, the operation, the history and the reminders together, so moving it needs a separate build after this one is checked. If one of these changes is made while a save is running, it is refused with a message and has to be repeated.
- Schema: no changes.
- Tests: add `check-build117.sh`. It takes the saving code directly from `Store` and writes real files. It covers changes during a save, a rejected database, a file held by another process, a closed screen, cancellation, old data and automatic saves. Only the models, the database check, the notification and the background time of iOS are replaced. Extend `check-model.sh` with the background check of captured payments. There are still 47 UI scenarios, and none covers the new saving.
- Verification: no Swift toolchain was available. An independent Python model went through every order of the steps in ten combinations of changes, with failures, cancellation and closing the app in any state: 44 178 states and 457 158 checks. Everything shown as saved was on the disk, no saved change disappeared, and every captured payment was in the queue or on the disk. The model of Build 116 still passes 46 838 checks. The parts of `Store` used by `check-build117.sh` and `check-storage-recovery.sh`, and the capture code used by `check-model.sh`, were put together as in these tests and passed the bracket, string and spacing checks. These tests were not run. `check-build117.sh` adds one more known incomplete code block, six in total, because its first part is completed with the code of `Store`. Models do not cover Swift tasks, iOS background time, screens or speed, and the speed was not measured. The strict source manifest matches. Swift compilation, regression scripts, iOS build, XCUITest, visual checks and device behavior have not been run for Build 117. No full iOS build of Build 109–116 has been reported.

# Build 116 — Ordinary spending, reminders and one forecast

- Fix ordinary spending. Every purchase at a shop was left out if a scheduled payment had the same name. With groceries of 100 ₴ and coffee of 10 ₴ a day, a payment named after that shop turned 110 ₴ into 10 ₴, also in the cautious forecast. Now only linked payments and operations proved by the schedule are left out of the usual forecast. The proof is the same whole name, amount and currency, and a date at most 3 days from a scheduled one. Each date can take one operation, so history loses no more than the schedule contains. The cautious forecast leaves out only linked payments.
- A recorded future operation that is proved to be a scheduled payment no longer replaces ordinary spending.
- Fix reminders. The editor now saves a copy made when the button was pressed, and its fields are disabled until the end. Permission and the date are checked before anything changes. After any later failure, or if the reminder changed elsewhere, the notifications are set again for the saved reminder. If even that fails, the app says so. `finamiSaveReminder` is the only order of these steps for the editor.
- Setting the notifications of one reminder is now all or nothing. Before, if the dates for short months failed, the main notification stayed, although the app said that it was not set. This also applies after payments and scanned installments. iOS cannot change the database and notifications in one step, so a forced stop between the two can still leave a difference.
- Contracts. The same bank and four digits are strong evidence but not a guarantee, so the cautious forecast still counts the payment separately. A link made by the user is the only confirmed local connection and now decides first. The contract of an already linked operation identifies its payment without typed digits, and the same contract proves nothing for another payment. Contradictions give only a hint. This needs no new data. Contracts are compared through an index.
- Daily amount. The Cash Flow screen, its home block and the assistant use one value. A complete forecast shows "Рекомендовано на день". Without ordinary spending it is "Теоретична межа на день". With unknown exchange rates no amount is shown.
- The assistant no longer has its own estimate of free money. That estimate counted future income as available and could disagree with Cash Flow. It now shows the Cash Flow assessment of the saved scenario, or of 30 days without one. Its monthly spending forecast answers another question and stays.
- The home block no longer calculates the forecast while it is being drawn. All forecasts use `calculateCash`, outside the main thread. While a newer one is being calculated, the old one is dimmed and marked. The forecast also updates at midnight, after a time zone change and when the app becomes active.
- Cancellation now also works inside sorting and comparing possible matches, recorded operations and ordinary spending.
- Not changed: the ledger, schedules and scenarios still share one financial revision. Separate ones need a complete list of fields, and a forgotten field would leave an old forecast without a warning. The calculation itself no longer blocks the screen. Opening times on a large database have not been measured, because the app cannot be run here.
- Schema: no changes.
- Tests: add `check-build116.sh` and update `check-build115.sh`. It covers the example above, scheduled dates, linked contracts compared with a plain search, daily amounts, stops inside long steps, and 1680 combinations of reminder failures and changes. It also forbids a second way to calculate a forecast. One UI check was updated, and there are still 47 UI scenarios.
- Verification: the review reports a Swift test of Build 115 for ordinary spending. The other findings come from reading the code. This does not cover the Build 116 code or the iOS build. No Swift toolchain was available here. An independent Python model passed 46 838 checks, including 20 000 random sets of contracts, 2000 random purchase histories and 1680 reminder cases. While it was being written, the model and the Swift test both contained an impossible case: another screen deleted a new reminder whose random ID only its editor knows. Only this case was corrected. The models of Build 111–115 still pass 14 621, 4528, 15 524, 40 042 and 35 433 checks, but those of Build 113–115 use their older rules. Models do not cover Swift cancellation, system notifications, `Store`, screens or speed. Swift files and test code passed bracket, string and spacing checks, the new source rules were also checked by a separate search, and the strict source manifest matches. Swift compilation, regression scripts, iOS build, XCUITest, visual checks and device behavior have not been run for Build 116. No full iOS build of Build 109–115 has been reported.

# Build 115 — Payment identity, one assessment and real cancellation

- Fix contract identity. Four equal digits confirmed a payment even if the contracts belonged to different banks, so −600 ₴ could look like 200 ₴ in the usual forecast. Only a repayment with the same bank and the same four digits now confirms a loan payment. Different banks are never matched. An unknown bank, or two contracts that cannot be told apart, gives only a hint. `FinamiContractIdentity` is the only rule, also for historical payments and the order of suggestions.
- An installment has a new optional field "Банк договору". Contracts saved earlier have no bank, so until it is chosen their payments are only hints and both forecasts count them separately. Operations get contract digits only from PUMB statements.
- Fix unknown operation types. One `nil` meant both "any type suits this payment" and "the type of this operation is unknown", so an unclassified debit could confirm a loan payment. These are now different values. An unknown type, including a transfer, confirms nothing.
- A name confirms only a known purchase, never a loan payment, and the whole name has to agree. "Bolt" used to confirm "Bolt Food". Words such as "com" or "ТОВ" are ignored.
- Fix clearing. "Очистити сценарій" now checks both the scenario and all incomes. If another Cash Flow screen changed them, nothing is removed. Its own income changes do not block it. Saving, clearing and incomes are the only changes of the scenario, all in one file, and a test forbids others.
- Same problem found elsewhere: a reminder editor can stay open in another tab while a payment moves or removes its reminder. It could overwrite the newer reminder or bring back a removed one. It now checks this before the notification is set and again before saving.
- Fix the home block. The Cash Flow screen, its home block and "А якщо?" use one assessment of both forecasts. The home block shows the range of the final balance and the most serious risk, for example "За обережним прогнозом може не вистачити 600 ₴".
- Fix "А якщо?". A simulation is never more complete than its forecast. If no shortage is found but something is unknown, it says "За відомими даними нестачі не знайдено, але прогноз неповний". The same happens if the payment or purchase is after the period, or the chosen payment is no longer in the forecast.
- Cancellation: an outdated calculation is now stopped, not only ignored. Reading a long journal and normalizing names moved from the main thread to the cancellable part. A stopped calculation gives no result at all. Health Check can stop between its stages and between photos. The main thread still copies the data, builds schedule dates and, after a change of the journal or accounts, the shared ledger index.
- Cache: `financialRevision` changes with everything except appearance-only changes, so a new color no longer recalculates the forecast or makes three saved analyses old. Everything else counts as financial, so a new field cannot leave an old result in the cache. Saving still uses the full revision. Privacy is checked separately.
- Schema: add optional `Obligation.creditBank`. Older builds ignore it and lose it on their next save.
- Tests: add `check-build115.sh`: every combination of types, contracts, collected data, clearing, the shared assessment, simulations, a stop at every checkpoint and the source rules. Update `check-53.sh`, `check-build113.sh` and `check-build114.sh` for the new identity. There are still 47 UI scenarios, and none covers the new behavior.
- Not changed: the assistant has its own estimate "Вільні власні кошти" with a possible shortage. It includes operations with a later date, so it can disagree with Cash Flow. The contract, subscription and account editors do not check all saved fields. They open in sheets, and no way to change their record meanwhile was found. On a cache miss the home block still calculates on the main thread, and an open screen does not refresh at midnight.
- Verification: the review reports Swift tests of Build 114 functions for the contract digits, the unknown type and simulations of an incomplete forecast. They do not cover the Build 115 code or the iOS build. No Swift toolchain was available here. An independent Python model passed 35 433 checks: the rules above, 3000 random sets of contracts, 12 000 random forecasts and simulations, and 4000 random sequences of income changes. The models of Build 111–114 still pass 14 621, 4528, 15 524 and 40 042 checks, but those of Build 113 and 114 use their older matching rules. The new source rules were also checked by a separate search. Models do not cover Swift cancellation, `Store`, screens or speed. Swift files and test code passed bracket, string and spacing checks, and the strict source manifest matches. Swift compilation, regression scripts, iOS build, XCUITest, visual checks and device behavior have not been run for Build 115. No full iOS build of Build 109–114 has been reported.

# Build 114 — Cash Flow fixes and optimization

- Fix payment matching. In Build 113 an unrelated purchase with the same amount and a close date replaced an installment in the usual forecast: 1 000 ₴, groceries of 800 ₴ and an independent installment of 800 ₴ gave 200 ₴ instead of −600 ₴. A payment is now confirmed only by the same 4-digit contract or the same name (whole words), and the operation type must not contradict it. A purchase never confirms a loan payment, and a repayment never confirms a subscription. Different contracts are never matched. Confirmed payments count once in the usual forecast and twice in the cautious one.
- The same amount, currency and close date alone are now only a hint to check. Both forecasts count the payment separately, so this example gives −600 ₴ in both. Linked operations are still left out, one operation covers one payment, and nothing is linked automatically.
- Fix the period. A payment is compared only with operations before the end of the selected period. An operation after it no longer removes a payment inside it. For income the safer rule stays: a similar income recorded up to 5 days later is not added twice.
- Fix exchange rates. A recorded change that cannot be converted was counted as 0. The forecast is now incomplete, a known loss stays in it, and an uncertain gain is not added. Changes after the period do not matter, and an empty account without a rate does not make the forecast incomplete.
- Daily amount: the screen shows the recommended amount from the cautious forecast and the one from the usual forecast. The home block shows the recommended one. Both leave out ordinary spending, so they differ only when a confirmed payment may be a repeat.
- Health Check: a backup is also recommended for accounts, opening balances, budgets, rules, categories, settings and any other difference from a new database. If the data cannot be compared, a backup is recommended.
- Found during this work: matching could miss a pair three calendar days apart across the 25-hour day of the clock change. Transfers to own accounts outside the totals could look like payments. Both are fixed.
- Matching searches an index by currency, date and, when it must be exact, amount. Recorded operations no longer build a ledger index each, and Health Check uses one index for all accounts.
- Store keeps up to four complete forecasts for the current database version and day. "А якщо?" reuses the prepared forecast and recalculates only the balances.
- The screen waits 250 ms after typing and calculates outside the main thread. Reading the database still happens on the main thread and is cached. Until the new result is ready, the previous one is dimmed and the title says that it is updating. Hidden or invalid amounts remove it at once. A result calculated for older data, or finished after amounts were hidden, is dropped.
- Saving a scenario keeps the current incomes. If the scenario or an income was changed or deleted after it was opened, saving is refused with an explanation. The button shows when the scenario is saved, and there can be at most 100 incomes.
- Hidden amounts: the Cash Flow forecast, its home block, the assistant's spending forecast and cash flow, and the category comparison are not calculated only to be hidden. The number of overdue payments is still shown.
- Schema: no changes.
- Tests: add `check-build114.sh`, update `check-build113.sh` for the new matching, and add one UI scenario, 47 in total.
- Verification: the review reports Swift tests of the Build 113 matching functions for the first two errors. They do not cover the Build 114 code or the iOS build. No Swift toolchain was available here. An independent Python model passed 40 042 checks: most numbers in the new Swift test, 8000 comparisons of indexed and plain matching, and 3000 random forecasts with recorded operations. The models of Build 111–113 still pass 14 621, 4528 and 15 524 checks; the Build 113 model uses its old matching rules. The models do not cover collecting data in `Store`, saving, the backup check, screens or speed in Swift. Swift files and test code passed bracket, string and spacing checks, and the strict source manifest matches. Swift compilation, regression scripts, iOS build, XCUITest, visual checks and device behavior have not been run for Build 114. No full iOS build of Build 109–113 has been reported.

# Build 113 — Cash Flow

- Cash Flow replaces the planning screen and its calculation; the two are not kept side by side. The home forecast block and "А якщо?" use the same forecast. Open it from "Ще", the assistant, search or the widget link.
- Fix an error of the previous planning: its opening balance included operations with a later date, so an income recorded for the 12th counted as available today. Cash Flow starts from own money at the end of today. Every later operation changes it on its own day by the ledger's rules: transfers between included accounts change nothing, and a credit card takes only the own money on it. Balances elsewhere in the app are unchanged.
- Income: any number of one-time or monthly incomes. A monthly one keeps its day after a shorter month. Income counts from tomorrow. One that looks like an income in the journal (up to 5 days and 10% apart) is not added twice, and a note says so. These entries never become operations. The single income of an older scenario is kept and moves to the new list when the list is first changed.
- Ordinary spending: from history, with separate workdays and weekends when there are 8 weeks, or entered by hand. Today counts only what has not been spent yet. Accounts outside the totals are left out. With schedules on, expenses linked to payments or with the same name as a scheduled payment are left out, so they are not counted twice. A recorded future expense replaces ordinary spending only in its own category and month, and only up to that category's usual share. An older scenario keeps its own daily amount. If the history is too short or the amount is 0, the forecast is called incomplete.
- Two lines. The usual line limits unusually large days. The cautious line uses the full average and counts possible repeats separately, and is never above the usual one. A scheduled payment looks like a journal operation when the amount and currency match and the dates are at most 3 days apart. A subscription also needs a matching name, and transfers between own accounts are ignored. Nothing is linked or removed.
- The result shows the hardest day, the possible shortage or use of the reserve, a chart, and every change day by day. Each balance is fully explained. On one day, payments come before income. Missed payments count today.
- "А якщо?" checks a purchase or a moved payment. It is not saved and changes no operation or schedule. A payment moved beyond the period is named, because it still has to be paid.
- Limits: one forecast for all included accounts, the current dollar rate, card debt only if it is in a schedule, and card purchases counted as own money. It is an estimate.
- Privacy: with any hidden amount, the forecast, chart, days and simulation are hidden. Health Check also names an expected income with a damaged date.
- Schema: add optional `ForecastPreferences.incomes`, `weekend` and `spendingFromHistory`, checked when loading, saving and restoring. Older builds ignore them and lose them on their next save. "Очистити сценарій" also removes the incomes, so it now asks first.
- Tests: add `check-build113.sh`; extend the planning and Health Check tests; add one UI scenario, 46 in total.
- Verification: no Swift toolchain was available. An independent Python model passed 15 524 checks: the numbers in the new Swift test, 2500 random forecasts, and 1500 random sets of repeats and recorded operations. Every balance was fully explained, and the cautious line was never above the usual one. The models of Build 111 and 112 still pass 14 621 and 4528 checks. Collecting the data in `FinamiCashFlow.swift` and the screen are not covered by a model. Swift files and test code passed bracket, string and spacing checks, and the strict source manifest matches. Swift compilation, regression scripts, iOS build, XCUITest, visual checks and device behavior have not been run for Build 109–113.

# Build 112 — Health Check

- Add Health Check: one screen for six areas. It combines existing checks with new ones. Every result has a status, an explanation and, where there is something to do, a way to the right screen. It only reads data on this iPhone: it fixes, deletes and sends nothing. Open it from "Ще", Diagnostics or search.
- Schedules: use the same calculation as the totals and name the payment that stops one (a damaged or very old date). Also report a missing amount, three or more missed payments, a next date more than 5 years away, and an installment or regular payment without a monthly amount. Where an incomplete schedule stops a total in obligations, planning, the assistant or the calendar, "Знайти причину" opens this screen.
- Records: database limits, accounts, repeated bank keys, possible transfers and payment links. Similar operations are checked for the last 30 days only, because older pairs cannot be marked as checked.
- Balances: compare visible accounts with bank balances no older than 30 days. A hidden account is not compared at all, so its result cannot reveal whether it differs.
- Inbox: unreadable files, events waiting for more than 3 days, and saved operations that need an answer.
- Backups: read the newest local copy and its photo files and check its limits. Restoring has further checks of its own. Finami now remembers on this iPhone when a JSON or encrypted copy was last exported. It cannot know where that file is or whether it still exists, and says so. CSV does not count.
- Settings: the message recognition test, a missing dollar rate, notification permission, reminders that are not scheduled, and 64 or more scheduled notifications.
- Besides "Добре", "Перевірити" and "Помилка" there is "Не перевірено", for example when there is no recent bank balance. An incomplete check is never called good. A result belongs to one state of the data and privacy settings. Any change hides it until the next check, which starts automatically. The status is also written, not shown by colour alone.
- Schedules: an endless schedule with too many dates is recognized before any date is built. Results are the same as in Build 111.
- Schema: no changes. The export date is kept in the settings of this iPhone and is not part of backups.
- Tests: add `check-build112.sh`, extend `check-build111.sh`, and add two UI scenarios, 45 in total: the named broken schedule with its editor, and the way to it from incomplete obligations.
- Verification: no Swift toolchain was available. An independent Python model of the dates, limits and summary status passed 4528 checks; 124 schedules that are too long gave the same result with and without the early exit. The Build 111 model still passes its 14 621 checks. Collecting the data, reading copies and the screen itself are not covered by a model. Swift files and test code passed bracket, string and spacing checks, and the strict source manifest matches. Swift compilation, regression scripts, iOS build, XCUITest, visual checks and device behavior have not been run for Build 109, 110, 111 or 112.

# Build 111 — Hidden amounts, one schedule and honest totals

- P0, hidden amounts: `visibleMoney` checks only the global switch. With one hidden account or subscription, the assistant still showed the forecast, cash flow, share of income, coming payments, free funds and budget messages. The same error was in planning (with its chart and shortage date), envelopes, the credit center, largest expenses, totals on the Accounts screen, the credit summary, balances and monthly totals by currency, and calendar totals that include payments from a hidden account. All of them now use one rule (`aggregatesMasked`, `aggregateMoney`), which also covers charts, percentages, rankings and warnings. The simple home screen and monthly payment totals use the same rule.
- Also hidden: the price, price change and basis amount of a regular payment linked to a hidden account, charge or subscription; a hidden subscription in the credit center; the current balance and difference in screenshot reconciliation; the "not enough funds" message for a hidden account; and whether a hidden account differs from the bank. Financial summaries also leave out payments of hidden subscriptions.
- P1, schedules: there were two calculations, and the monthly one dropped a whole schedule after a single missed date. The second one is removed. `finamiPlannedOccurrences` and `duePayments` are now used by the calendar, monthly totals, planning, obligations and export. A weekly payment of 100 missed on 25 November gives 500 for December and 100 overdue. Planning now includes every missed date today; it used to include only the first.
- P1, incomplete totals: the 2400-step limit returned a partial list without a sign of an error. The first needed period is now found directly and confirmed by the calendar, and what is left of a debt is calculated, so an old start needs no limit. If a schedule cannot be complete (damaged date, more than 10 000 dates in one answer, overflow), the result is nil. No total, forecast or calendar file is made, and the screen says why. `overduePeriods` had the same limit and is fixed too.
- P1, utilities: in utilities, communications and rent, a rise is a new tariff only when all earlier amounts (up to five) differ by no more than 1%. Otherwise the changing-bill rule is tried first. Three different amounts are not enough for a suggestion. A constant price that rises is still reported.
- P1, editors: the 0.4-second timer is removed. An editor that fills in values reports `ready` in the same update as the last of them, and only then is the starting state saved. The account editor also no longer replaces entered values when returning from another screen. How this behaves with real gestures needs a device check.
- P1, forecast: the result is now a range. The lower bound assumes that all planned operations are part of ordinary spending, the upper bound that none are. The estimate between them compares each category separately, so planned rent no longer replaces food. With 18 000 spent, 6 000 ordinary and 10 000 independent planned, it gives 34 000 instead of 28 000. A neutral notice appears when only the upper bound is above the budget. Payments that exist only in schedules are not part of this forecast.
- P2, performance: coming payments, saved rules (with names normalized once) and the spending forecast are cached until their own data changes. Accounts are compared in detail only when they change. Category suggestions reload only when operations, rules or categories change. Price changes are matched by name and currency, and the usual price is read from a sorted list. Speed on a large journal has not been measured.
- P2, editors: the USDT, partner-group, reminder and category editors use the shared protection. Pushed reminder editors replace the back button and back swipe. Installments, debts and subscriptions now open in sheets from the credit center and payment details; as pushed screens they had a second back button that skipped the question. Switching tabs can still close a pushed reminder editor without a question.
- Not done: the remaining redesign needs the approved photos, which have not been received. No new features were added.
- Schema: no changes. Formats and saved data are the same as in Build 110.
- Tests: add `check-build111.sh`, which compares schedules with a plain period-by-period calculation without a limit. Extend the payment tests, and update older tests for schedule results that can be nil. Add two UI scenarios, 43 in total: one hidden account with the global switch off, and unsaved changes in a reminder.
- Verification: no Swift toolchain was available. The project owner reported additional Swift tests that confirmed the overdue, 2400-step and utility errors in Build 110, and found the privacy error by reading the code. Those tests were not repeated here and do not cover Build 111. An independent Python model passed 14 621 checks, including 8097 schedules compared with the plain calculation; it has no clock changes, which only the Swift test covers. A .NET model that uses the patterns from `AutomationCore.swift` passed 229 checks. Swift files and test code passed bracket, string and spacing checks, and the strict source manifest matches. Swift compilation, regression scripts, iOS build, XCUITest, visual checks, widgets, Shortcuts and device behavior have not been run for Build 109, 110 or 111.

# Build 110 — Main designs

- Finami Design: the owner chose five main designs: "Ліміт дня", "Гаманець", Original · Classic, Bento Focus and Finami Crimson. They are in one first row.
- The other six (Aurora Glass, Neo Classic, Graphite Pro, Soft Glass, Sapphire Blue and Obsidian Black) are under "Інші дизайни". The list is everything approved that is not a main design, so none can be left out. The section is closed at first, or open when one of its designs is in use.
- Nothing was removed or changed in any design. The design in use, its settings, saved presets, widgets and "Повернути" work as before. No schema, financial or navigation changes.
- Tests: add one UI scenario, 41 in total. It checks both lists, opening and closing the section, and a design in use from that section.
- Verification: no Swift toolchain was available. A script read the design lists from `FinamiUI.swift`: 11 approved designs, 5 main and 6 others, without repeats. Swift files and test code passed bracket, string and spacing checks, and the strict source manifest matches. Swift compilation, regression scripts, iOS build, XCUITest, visual checks and device behavior have not been run. The limits listed for Build 109 still apply.

# Build 109 — Balance ownership, forecasts and safe editors

- P0, bank balance: a reported balance could be recorded for another account in the same currency when the account was changed in review. Learned answers (Build 108) added a second way. An event now keeps the account found from its message (`balanceAccount`), and `recordCapture`, the only place that writes a balance, requires the operation to use it. A balance with an unknown account is not recorded. Review says when the balance will not be used.
- Assistant test: the Build 108 check required every item of advice to be positive. With its data the forecast is correct, and a neutral growth notice is correct too (170 000 against 100 000 for the same 18 days). The check stopped the script, so the reminder checks after it did not run. It is now split into separate checks.
- Learned answers: one tap in the inbox recalculates the suggestion and saves only if it is still the same. Lessons are checked one by one while a database or backup is read: key format, 1–999 confirmations, type, date and text length. Damaged entries are left out and the newest 500 are kept, so hints never block access to financial data. Saving stays strict. The JSON format is unchanged.
- Category suggestions: before saving, recheck that the operation exists, still has no category, has the same type and description, and that the same available category would be suggested now. Save exactly what was confirmed and say how many suggestions were outdated.
- Forecast: keep money spent by the end of today, operations recorded with a later date this month, and ordinary spending apart. The total is spent plus the larger of the other two, because a planned payment may be part of ordinary spending. "Ліміт дня" reserves planned operations but does not show them as spent, and has a separate message when they would exceed the budget.
- Ordinary spending is now an average in which unusually large days are limited (`limitedMean`): separate workdays and weekends with 56 days of history, one value with 28 days, otherwise the average of this month. The Build 108 median was too low. In synthetic histories of four spending profiles, the mean error changed from 12% to 11%, 42% to 34%, 26% to 20% and 28% to 26%. This does not prove accuracy for a real journal.
- Regular payments: besides similar weekly and monthly charges, suggest monthly bills with changing amounts (exactly one charge in each of four months; communications, utilities and rent only) and yearly payments (2–3 charges about a year apart; selected categories only). Keep an agreed day of 29–31, name the basis of every suggestion, and do not report price growth for changing bills. Nothing is added without confirmation.
- Future obligations: a new screen for 3, 6 or 12 months of installments, debts, regular payments and subscriptions, with overdue payments and currencies kept apart. It shows no total for invalid data or an overflow. Unconfirmed suggestions are not included. Open it from "Ще", Assistant or Planning.
- Reminders: February dates are scheduled for exact years, on the real last day and only when the main reminder does not fire. A leap year no longer has two. The next three dates are renewed once per launch, only for reminders already active on this iPhone and without asking for permission. This also replaces the old yearly 28 February, so reminders do not need to be saved again.
- Performance: advice makes one pass over the journal and then reads only recent rows. Recurring detection normalizes each distinct name once. Advice, regular payments and the number of saved operations that need an answer are cached until their data changes. The Wallet design finds the latest rows without sorting the whole account history.
- Editors and sheets: operations, accounts, obligations and subscriptions share one Cancel button, block swiping away unsaved changes and ask before discarding them. Short sheets and full screens inside sheets share their heights, drag indicator and close button. The reminder, USDT and partner-group editors and some individual sheets are still separate.
- Schema: add the optional inbox field `balanceAccount`. Database fields are unchanged. Builds before 108 still ignore lessons and lose them on their next save.
- Tests: add `check-build109.sh`; extend the capture, Store and assistant tests; update tests for the new forecast, reminder and lesson rules. Add one UI scenario, 40 in total, and require the discard question in the editor scenario.
- Verification: no Swift toolchain was available. Outside this work, the project owner reported that five Build 108 test sets passed and the assistant test failed, and that a Swift test confirmed the balance error. Those runs were not repeated here and do not cover Build 109. A .NET model that uses the patterns from `AutomationCore.swift` passed 229 checks. An independent Python model that also builds the complete advice list passed 4987 checks. Swift files and test code passed bracket, string and spacing checks, and the strict source manifest matches. Swift compilation, regression scripts, iOS build, XCUITest, visual checks, widgets, Shortcuts and device behavior have not been run for Build 109.

# Build 108 — Safe capture, learned answers and two designs

- P0, unfinished payments: automatic posting relied on a list of bad words. In a parser model, 47 of 50 synthetic failed, planned or pending messages were allowed, including the two reported ones. It now needs proof: every word about the operation, outside the shop, card and amounts, must be a known word of a finished purchase (`settledWord`), and the whole text, including the shop name, must not contain a negation, future or pending status (`unsettled`). Other wording goes to review. Definite failures are dropped. A possible hold ("очікує", "pending") is kept for review because it may be real spending. A bill label without a card mask no longer counts as a card label.
- P0, Apple Pay: only the exact amount format is money. Extra words, brackets, marks or a sign need the amount to be entered. The search for an amount inside other text was removed.
- P0, bank balance: changing an event's currency clears the reported balance. Routing and manual review share `changeCurrency(to:)`.
- Events marked by an older parser (no `rules` revision) are never posted automatically, including those still in the queue after the update.
- Payments: undo also checks and restores `dueDay`; older undo records still work. One payment closes exactly one period in every flow (`FinamiRecurrence.nextDue`). The subscription editor used to skip missed periods; it now shows how many are overdue.
- Reminders: monthly reminders on days 29–31 skipped shorter months. Each shorter month now has its own yearly reminder on its last day. On the 29th, a leap-year February has two. Save existing reminders once to apply this.
- Privacy: hints contain only an amount and a known currency; hints queued by Build 107 are cleaned when read. Every scene has its own privacy cover.
- Performance: each capture pattern is compiled once. After a failed save, the timer returns before rebuilding the ledger index until the pause, queue or database changes. The inbox builds one index for the whole list instead of one per row.
- Navigation: do not pop during a transition or under a presented sheet. The only state-bound link (`FinamiScan`) belongs to a screen that is closed as a whole.
- Inbox: Operations counted only new events, while Home also counted saved operations that need an answer. Both now use the same total and list, with a reason beside every item.
- Learned answers: after review, Finami can remember the type, category and account for the same message words or the same Apple Pay shop, and suggest them next time. One tap confirms a suggestion only when the amount is visible, nothing else is open and there is no duplicate. Keys are SHA-256 of the words without digits; text and amounts are not stored. Lessons never post anything, never override a written direction, are limited to 500 and can be deleted. A reviewed unknown Apple Pay card can be linked to its account.
- Categories: after saved rules and known shops, suggest a category from the user's own journal (3 operations with 80% agreement, or 4 with 90% for another branch of a chain) and show why. Used in review, editor, scan, statement import and voice. An automatically posted purchase can also receive this category. Assistant → Categories proposes categories for uncategorized operations and changes them only after confirmation.
- Assistant: daily limit, forecast based on a typical day (the median of 28 days, so one large purchase does not distort it), growth over the same days of both months, and unusually large purchases. Each item names its basis. It is off while any amount is hidden. Everything runs on the phone, with deterministic rules and no language model.
- Designs: add "Ліміт дня" and "Гаманець" from the approved mockups, each with its own home screen, dock, light and dark colours and large-text layout. The daily limit is fixed in the morning and reduced by today's spending; the mockup divided the remaining budget again after every purchase. Other enabled blocks follow below. System fonts replace the mockup fonts. The other mockups were not added.
- Dock: the "+" was in the third of six slots. The eight designs with that dock now have two tabs on each side of a centred "+". Reports open from Home and from "Ще". Original · Classic keeps its five-tab dock; the new designs keep all five tabs.
- Layout: journal columns no longer move with the amount, blocks side by side have equal heights, dock titles share one line, and account subtitles no longer start with a separator. In these eight designs and the new ones, the budget block also shows today's limit.
- Accounts: add one screen with separate visibility for Home and Accounts. Open it from the account block, Accounts, the new designs' menu or Finami Design. Totals and the ledger do not change. The balance widget still includes only accounts visible in both places.
- Finami Design: a large preview, labelled rows of designs drawn with their real colours, a fixed Apply button and a way back to the previous design. Layout is now a small "Основне / Більше аналітики" switch, hidden where it has no effect.
- Shortcuts: compared with Build 106, existing action names, parameter keys, titles and base types are unchanged; only Wallet parameters became optional. No Apple statement found confirms that saved shortcuts keep working after that change, so it needs a device check. The guide recommends adding the action by hand: one forum report says "Always Allow" is not kept for an action imported from a file.
- Schema: add optional `Database.captureLessons`, `FinamiObligationUndo.dueDay` and inbox fields `rules` and `templateKey` (`walletKey` is used only in memory). Older builds ignore them and lose the new database fields on their next save.
- Tests: add `check-build108-capture.sh` and `check-build108-assistant.sh`; extend the Store, payment-undo and schedule tests; change Build 107 expectations for structured hints and the one-period rule. Add five UI scenarios, 39 in total. The existing 18-combination matrix now also checks the centred "+"; the two new designs have their own scenario.
- Verification: no Swift toolchain was available. A .NET model that uses the patterns from `AutomationCore.swift` passed 229 checks. Independent Python models of dates, reminders, the daily limit, category history and forecast passed 3776 checks. Swift files and test code passed bracket, string and spacing checks, and the strict source manifest matches. Swift compilation, regression scripts, iOS build, XCUITest, visual checks of any design, widgets, Shortcuts and device behavior have not been run.

# Build 107 — Capture reliability, privacy and payment dates

- Apple Pay: make every parameter of the two existing Shortcuts actions optional, with unchanged names and types. With Run Immediately a missing required value ends the run before `perform()`, so the payment left no trace. Add "Finami: Apple Pay · надійний запис", which takes the amount as localized text with its currency. A missing, zero, negative, unclear or foreign amount is queued as `amountMissing`, never converted and never posted; review asks for the debited amount. The currency next to the amount wins over the fixed field. A USD purchase on a UAH card asks for the UAH debit. Use an already granted notification permission to report a payment that needs its amount; never request one.
- Bank messages: accept `100.00UAH`, a currency before the number, comma, dot and space grouping, invisible marks, a typographic minus, a Latin "i" inside Ukrainian words, transliterated operation words, `Bal.`/`Бал.`, a balance before the operation, card labels in other grammatical cases, shop numbers and a message sent only as the title. Ignore labelled balances and rates, zero fees, and planned debits or credits. A transfer, contradictory words, or a card operation without a type goes to review, where the user must choose the direction (`directionUnknown`). An unsigned operation without a type and balance is still not guessed.
- Fix wrong amounts: digits of a card mask, time or date could join the amount. `*1234 500.00 UAH` was read as 1 234 500.00 and `12:30 500 UAH` as 30 500.
- Fix partial-word matches: "coffee" counted as a fee and blocked automatic posting, "HOTPOINT" as a one-time password, "Альфа-Банк" as А-Банк and "Приватна …" as ПриватБанк. Recognize accounts named only "Mono" or "А банк".
- Strengthen refusals: plain, transliterated and Russian security codes, 3-D Secure, and failed, cancelled, unpaid or unexecuted operations. Automatic posting still needs one plain purchase: one unrepeated amount, an explicit merchant, and no foreign currency, transfer, cash, loan or non-zero fee. Message fingerprints still use the original text, so earlier replay protection keeps working.
- Diagnostics: add a bank-notification journal with time and status only (100 entries, 30 days, the same storage rules as the Wallet journal). Show the real Wallet status in Diagnostics; it displayed "no calls" after a failed one.
- Privacy: cover the scene from a separate window above sheets and alerts as soon as it resigns active. The SwiftUI overlay stayed below them. Keep that overlay as a second layer. After locking, keep the window briefly while open sheets close.
- Navigation: observe the keyboard outside the lock screen and reset its state on locking, so the dock cannot stay hidden. Tapping the current tab again closes its screens or scrolls to the top and keeps search, filters and rows; rebuilding the tab is only a fallback. Split the tabs and dock out of the `Root` body.
- Payment dates: count monthly and yearly dates from the agreed day. 31 January is followed by 28 February and 31 March instead of 28 March. Payments, calendar, monthly total, export, billing cycle and editors use `FinamiRecurrence`. A date chosen by hand becomes the new agreed day. Dates already moved by earlier builds need one manual correction. A late subscription payment recorded in its editor no longer shifts the cycle.
- Widgets skip a hidden nearest subscription and show the next visible payment. A failed reminder save restores the saved notification. The background timer waits ten minutes before retrying the same failed automatic batch instead of repeating its alert every few seconds.
- Schema: add optional `Obligation.dueDay`, `SubscriptionRecord.billingDay` and inbox-only event fields. Ledger amounts and rules are unchanged. Older builds ignore the new dates and leave incomplete inbox files unread; they do not delete them.
- Tests: add `check-build107-capture.sh` and `check-build107-schedule.sh`, extend the Store harness, and compile `FinamiRecurrence.swift` in ten existing scripts.
- Verification: no Swift toolchain was available. A .NET model that uses the patterns from `AutomationCore.swift` passed 132 checks, including cases from existing scripts, and matched 40 expectations from the new capture test. A date model passed 4231 checks. All Swift sources and the new test code passed bracket, string and spacing checks, and the strict source manifest matches. Swift compilation, regression scripts, iOS build, XCUITest, widgets, Shortcuts and device behavior have not been run. The separate window, tab return and new Shortcuts action need a device check. Bank formats other than PUMB still need anonymized samples.

# Build 106 — CI type-check hotfix

- Fix simulator build failure at `FinamiOperationSelection.swift:80` (Xcode 26.6 / Swift 6.3.3, commit ad3af5c0). Split the trigger, sheet, search, groups and non-generic selection button into separately type-checked views. Preserve selection, cancellation, search, detents and accessibility identifiers.
- Split the appearance selector into independent trigger, sheet and choice functions to reduce the related long-expression warning. No UI behavior, financial rules, persisted schema or build-number changes intended.
- Local verification: Swift syntax parsing for both changed files, 85 design policy checks, 13 ledger XCTest, strict source manifest. Actual iOS type-check and UI tests require a new CI run.

# Build 106 — Original Design 4.0 · development candidate

- Register five independently selectable Original designs: Neo Classic (warm cream/gold), Graphite Pro (charcoal/gold), Soft Glass (pearl/rose), Sapphire Blue (navy/blue), Obsidian Black (AMOLED/silver). Retain the previous Dark Classic key and all earlier styles; no implicit migration of old preferences.
- Route the five new designs through concept Home, Operations, Accounts and adaptive report panels. Add a separate capital card, real monthly metrics, working shortcut grids with variant-dependent geometry and Pro modular pairing, individual account rows and bank-specific thumbnails. Keep all enabled dashboard blocks and their order. No fictional chart points or demo amounts in live screens.
- Use adaptive light/dark tokens; apply theme mode by default when selecting a new Original from System mode, retain explicit Light/Dark mode and custom accent. Studio presets select matching report charts, payment and editor component styles. Shared sheet uses actual editor routes for manual capture, voice, OCR, transfer, installment, subscription and goal. Root owns extra-editor presentation and clears it when locked in background.
- Apply palette surfaces in editor, subscriptions, installments, budgets, categories, calendar and reports; extend widget accent mapping. Mask budget aggregates/progress with shared privacy policy. Legacy designs remain selectable. No financial model or ledger changes.
- Extend the QA matrix to 18 design/layout combinations plus shortcut attachments. These are test definitions, not actual iOS screenshots. Linux: 85 design policy assertions, 13 ledger XCTest, previous Build 104/105 targeted shell suites passed. Full regression, Xcode type-check, UI screenshots, widgets/device rendering and pixel parity with concept art remain unverified.

# Build 105 — Identity & Storage Safety

- Use a native-currency/amount/direction review index for captured payments, including transfer destination legs and actual grouped bank-leg timestamps. Reuse it for a batch, insert accepted operations before the next candidate, and avoid building it when the queue is idle. Similarity remains a review signal, never automatic deletion or merger.
- Match registered additional card masks, require unique scoped matches, and reject shared-mask ambiguity even when a default account is present. Existing wallet alias bindings and explicit manual review remain available.
- Serialize cooperating ledger and appearance writes with a nonblocking advisory lock on a stable side file. Compare persisted appearance generation before healthy commits; preserve newer ledger bytes on stale/busy writes. Startup photo migration also takes the lock and checks generation and attachment payload. Recovery and legacy nil-generation cases retain limitations; appearance writers sharing the same generation are not yet conflict-merged. The generation check parses the ledger JSON and adds I/O, so large-device performance still needs measurement.
- Use checked calendar period construction; do not present a zero-valued financial report for an invalid date. Compute subscription monthly/annual estimates in Decimal, rounding once after aggregation, and return unavailable instead of clamping invalid input. Preserve separate currencies and privacy masks.
- Add shared account selection to capture review, additional card masks to selector search, search in upcoming payments, and apply existing privacy policy to linked payment history. Fix remaining-balance currency label and actual build description. Existing JSON schema, accounting amounts, payment schedules and approved designs unchanged.
- Verification: 13 Foundation ledger XCTest and 15 targeted shell suites passed. The optimized receipt and stable-safety suites did not finish; full regression, CryptoKit, iOS compilation, UI screenshots and physical-device Apple Pay not verified.

# Build 104 — Reconciliation & Refund Safety

- Cache the decoded reconciliation undo payload per view; refresh only when the payload changes. Recheck the live payload and exact operation history before restoring, using the existing atomic Store validation. No persisted schema changes.
- Reject invalid linked refund/compensation amounts and exceeded capacity using checked addition and bounded subtraction. Do not clamp or negate unchecked native amounts. Keep manual confirmation and commit validation unchanged.
- Bind the two audit transfer legs safely; use the shared privacy policy for audit and refund review amounts, including hidden subscription operations.
- Integrate only the requested changes into Build 103, not the supplied older batch wholesale. Keep the single app entry point and all previous safety fixes. Extend the receipt/refund regression suite with 16 cases.
- Local Swift syntax and Foundation-based regression checks; Xcode/iOS execution, visual verification, CryptoKit and full regression suite not run in this environment.

# Build 103 — Ledger & Runtime Safety

- Share the existing amount and aggregate bounds with checked ledger/activity constructors for unvalidated inputs; reject unsafe proposals rather than clamp balances. The validated Store path and exact minor-unit arithmetic remain unchanged.
- Check arithmetic before reconciliation previews and anchor calculations; hide aggregate reconciliation values when privacy requires it. Existing commit validation remains authoritative.
- Calculate monthly activity in one pass; resolve dashboard settings directly without merging every block for each Binding read. Keep live Binding values.
- Reject duplicate app entry points during source manifest checks; preserve the separate widget target. Guard Face ID against concurrent evaluation and stale callbacks after backgrounding or disabling the lock.
- Remove forced URL unwrap; use safe regex construction while preserving parser rules. Explicitly bound confirmed schedule rows.
- Local verification: 13 ledger XCTest, 24 schedule assertions, 13 index/cache assertions. Full iOS compilation, authentication on device and the complete regression cycle remain unverified.

# Build 102 — Integrated UX

- Extend shared selection sheets to OCR import type/bank/account/currency/category, subscription period/currency and obligation payment account. Preserve existing validation, confirmation and allowed currencies; OCR account sheets do not disclose balances.
- Add group/leaf report toggle, using signed existing category totals, with checked addition and no ledger/category migration. Group labels expand to existing category detail routes. Report privacy panel remains the authority.
- Canonicalize bank aliases and refuse automatic account selection on contradictory masked suffixes. No automatic deduplication or subscription cadence inference.
- Preserve immutable privacy cache across unrelated appearance updates; invalidate for hideAmounts, hidden subscriptions and all non-appearance writes. Mutation version checks retained.
- Widget snapshot adds optional nonfinancial style metadata, uses Decimal currency formatting, excludes hidden list/overview accounts, and distinguishes unavailable payment data from no payment. Original financial opt-in/lock checks retained. Widget accent uses current explicit palette or approved design default; system WidgetKit refresh timing is not guaranteed.
- Existing group and OCR regression suites extended; widget compatibility checks extended. iOS compilation and runtime verification pending. Full storage and currency/precision audit, Apple Pay device diagnosis, full visual fidelity, and category parent budgets remain open.

# Build 101 — Operation UX

- Reusable native iOS 16 selection sheet for operation type, entry currency, source and destination account, categories, receipt treatment and linked payment. Account and category search, accessible labels, current selection and cancellation; no persistence from opening or cancelling a sheet. Existing quick-entry shortcuts retained.
- Account options respect original source currency and cash-withdrawal filters. Same-account destination excluded and cleared if source changes to the destination. Existing financial locks, choice binding, currency conversion, payment confirmation and save logic retained.
- Category grouping is computed in one pass, preserves saved leaf names and never selects a first child implicitly. Group headings are not new persisted categories. Income/receipt categories remain flat. Favorites use a precomputed set for membership.
- Account picker amounts respect global/account/hidden-list and own/credit field visibility; balances not searchable. Derived transfer/FX amounts, compensation labels and grouped amounts respect existing operation privacy policy. Editable financial inputs remain editable.
- Extend category hierarchy regression and add XCUITest for editor selection, search, cancellation and transfer destination exclusion; update linked-payment UI test to use stable identifier. Xcode/iOS compilation and UI execution pending. No data schema or ledger arithmetic changes. Prior Build 100 settings and CI retained.

# Build 100 — Design Refresh

- Open the approved studio directly inside Finami Design; remove duplicate legacy style sections, retain advanced controls and saved presets in an explicit link. Preserve previously selected mode, font and explicit accent when applying a studio design.
- Replace accent, mode, font and card template menu pickers with native iOS 16 sheets, named options, independent swatches and samples; Cancel does not save, and a successful appearance commit closes the sheet. Card template applies only to supported components.
- Use a common palette registry and resolved accent for the shell and concept card outlines, icons, progress and journal. Retain semantic financial colors and style surfaces. Preview uses chosen default accent, with demonstration data.
- Include previous Quick Actions and Node 24 CI fixes. Set actual build number to 100. Add UI regression for appearance sheets, persistence and cancellation; adjust older home-layout test for studio-first screen. No ledger schema or financial arithmetic changes. iOS compilation and visual/device verification remain pending.

# Build 99 — Concept creation menu fix

- Remove the legacy bottom capture strip from Crimson, Aurora Glass and Bento Focus only. The central plus opens manual entry, voice capture and screenshot import on every concept tab; legacy designs retain their existing row. Close new capture sheets when the app locks in background.
- Add UI regression coverage for the menu and absence of the redundant strip in the design matrix. iOS compilation and runtime UI tests pending.

# Build 99 — Consolidation candidate (not release-ready)

- Build 96 + cumulative CI fixes as baseline; build number 99. No personal data included and no ledger schema changes.
- Shared `FinamiMutationPreparation` validates ordinary sync/async edits with the previous full invariant checks. Ordinary unlinked operation save uses off-main preparation, encoding and single-writer atomic persistence, with version checks and a disabled editor while saving. Linked payments, grouped metadata edits, deletion and other synchronous paths remain unchanged.
- Wallet diagnostics: separate atomic files containing only a timestamp, ID and enum status; retention on append (100 valid entries/30 days, best effort). Existing shortcuts remain compatible; failed invalid inputs are not replayable transactions. Accepted events still use existing retryable inbox.
- Capture review and statement reconciliation rank possible matches by merchant and date; all existing match guards stay in place. No automatic merge, deletion or amount changes. Capture review, import preview and legacy aggregate tiles mask financial values conservatively; explicit editable financial inputs remain editable.
- New-design dashboard has native concept cards for cash flow, budget, statistics, fees and savings. Precompute ring edges and obligation lookup. Original layout kept; safety masking strengthened.
- XCUITest matrix for eight combinations, attachment names `design-main-*` and `design-pro-*`; remove fixed-delay design loop. New regression tests for shared mutation preparation, Wallet journal and statement match. Source inventory regenerated.
- Remaining: full iOS compile/test/device and visual verification, precise 0.01 UAH case, installment currency, remaining ordinary write paths, cross-source identity engine and safe replay beyond existing inbox, broader OCR confidence/subscription and category analytics, remaining concept layouts/widgets/sheets, memory/performance and privacy audit. Not a completed 96–99 roadmap or production release.

# Build 96 — CI fail-fast update

- Added manual Quick Compile workflow: inventory, toolchain, dependencies and unsigned simulator build-for-testing (app, widgets, UI test target), without running tests or producing IPA.
- Full simulator/IPA workflow now validates inventory and compiles before host regression and simulator boot. Existing finance, encryption and UI release gates remain mandatory for IPA.
- Record SHA-256 for actual source checkout; missing baseline files fail immediately. Normal edits/additions are reported, strict comparison is available locally.
- Manual Simulator defaults to no IPA; Build Finami IPA still explicitly requests IPA. No app/ledger or build number changes.
- Local validation covers YAML, shell syntax and inventory failure simulation. Actual macOS/Xcode execution pending.

# Build 96 — Core Safety (phase 1)

- Start with storage writes locked until validated startup completes.
- Fail closed on unreadable appearance settings: hide amounts while preserving the ledger. Recovery can proceed using masked preferences; quarantine preserves unreadable originals.
- Centralized immutable privacy snapshot cached per Store mutation; history, CSV, concept aggregates, reports and export share the policy. Financial report panels are conservatively hidden when any account/subscription is private (including a selected unrelated account). Non-financial review stays available. No redesign.
- Bank statement candidate validation, linked payment/refund/group protection, undo encoding and JSON encoding run off MainActor. Existing version check and single-writer atomic commit remain. Explicit undo encoding failures now reject the import.
- CSV indexes account names once; dashboard groups computed once per body.
- New regression tests and repository development/invariant/release documentation.
- Scope limitations: ordinary synchronous editing and validation are unchanged; cross-process ledger locking not introduced (current architecture has one Store writer and separate capture/widget files); full privacy audit, installment currency, calendar audit and the 0.01 UAH discrepancy remain open. iOS compile and UI/device validation required.

# Build 95 — Concept Layouts (Development Preview)

- Approved concepts now use purpose-built compact account rows on home and the accounts tab, and compact upcoming-payment, subscription and installment modules instead of legacy oversized tiles. Account detail/history and payment confirmation routes retained.
- Bento uses paired accounts/subscriptions when adjacent and accessible, compact previews, split capital/expense metrics and real category donut with a remainder segment. Installment progress is derived from existing paid/target values, not fabricated. Existing enabled blocks and ordering preserved.
- Dedicated minimalist navigation with all five original tabs plus an independent add action; voice and scan retained. Original/legacy presets use their prior navigation. Existing specialized dashboard tiles remain for non-redesigned blocks.
- Account field selection and privacy respected in new rows; account balances and credit amounts labeled separately. No storage/ledger schema changes. Existing technical backlog remains open.
- CI captures eight home screenshots using synthetic DEBUG-only simulator fixtures. These captures are for human visual comparison, not an automated pixel-fidelity test. No personal data included.
- Local checks: 10 ledger XCTest, 77 design policy checks, 19 OCR checks, 6 hierarchy checks; Swift syntax parsing. Full iOS type-check, UI tests and screenshot review pending.

# Build 94 — Concept UI (Development Preview)

- New live dashboard composition for Crimson, Aurora Glass and Bento Focus: gradient capital hero, separate Aurora Pro KPI cards, category totals and real budget-limit bars, Bento paired modules and category share strip, editable journal with Pro columns. Uses the existing ledger and enabled-block configuration.
- New operation rows in the main journal and account history; original presets continue using their prior rows.
- New report/account surfaces, category icons and refreshed design studio preview. Existing payment, navigation, settings and editor routes remain in place.
- Aggregate masking for the new dashboard and inherited block masking in reused dashboard tiles. No schema or ledger mutations introduced by this redesign.
- No claim of pixel-perfect reproduction: full navigation/payment/selector redesign, complete independent layouts, real-device visual comparison and all outstanding storage/identity/OCR work remain pending.
- Local verification: Swift syntax parse, 10 ledger XCTest, 19 OCR text checks, 6 category hierarchy checks. iOS type checking and XCUITest require macOS/Xcode.

# Build 93 — Design & Accounts (Development Preview)

- Added eight selectable combinations of four approved visual presets and two existing layout profiles.
- Added account history, filters, and preselected-account editing.
- Added two-level expense category selection and grouped management without changing ledger identities.
- Added card thumbnails, category sheets and Privat24 alias.
- Incorporated previous Build 92 CI and capture patches. See FINAMI_ROADMAP.md for limitations and verification.

## Build 92 — development candidate (6.4.41)

Based on B89 Recovery Iteration 2 CI Fix. This is a partial implementation of the Build 90–92 roadmap, not a completed production release.

- PrivatBank transaction detail parser: signed payment, separate balance, status, comma-separated timestamp, masked card suffix, conservative bank/account matching.
- YouTube Premium monthly subscription suggestion with explicit confirmation; creates one expense and linked payment history in the same database mutation. Existing subscriptions are not duplicated or advanced automatically. Date and account remain subject to confirmation.
- History global privacy override, linked hidden subscription masking, amount-sort fallback, CSV amount redaction and conservative report export masking. This is not a full privacy/security audit; free-text descriptions and explicit backup exports can contain financial data.
- Bounded LRU caches for dashboard months/metrics, history and account activity. Broad invalidation is retained for safety.
- Recovery account name selectors and automatic loading of the operation identified by validation.
- Added transaction OCR regression script using a manually transcribed layout with synthetic card identifiers, integrated into CI. No actual private screenshot included.

Local verification: 13 new transaction OCR checks, 16 history/privacy checks, existing Build 60, 64 brand and 67 OCR scripts, and syntax parsing of changed Swift files. Apple Vision on actual screenshot, full iOS build, UI tests, and real database migration remain pending. No claim of fixing the previously reported one-cent discrepancy. Cross-process storage, full background validation/serialization, installment currency, complete identity engine and full redesign are not implemented here.

# Changelog — Finami Stable

## 6.4.41 (Build 89) — Ledger Integrity

- Спільна перевірка згрупованих переказів, рахунків, валют, звірки та зв’язків повернень на всіх шляхах запису/завантаження.
- Єдина функція руху коштів для поточного й історичного індексів; контроль дати та суми звірки при інвалідації.
- Кредитні корекції не застосовуються після зміни ревізії або рахунку; суми показуються в нативній валюті з урахуванням приватності.
- Додані XCTest і сценарії валідатора/реального завантаження бази. Формат JSON, App Group та шляхи даних не змінені.

## 6.4.40 (Build 88) — Architecture Candidate, накопичувальні зміни від Build 80

- Довідкові банківські метадані розстрочок, консервативний OCR парсинг і окремий Vision-сервіс.
- Фоновий пошук із контролем ревізії та скасуванням; фоновий атомарний запис великих імпортів/масових змін з резервуванням запису.
- Точне представлення копійок, захист парсингу виписок і черги автоматизації, версійність обміну з віджетами.
- Декомпозиція IzanamiFeatures, спільні константи геометрії дизайну, додаткові регресії.
- Не є завершенням усіх запланованих етапів: див. [межі реалізації](docs/stable/build88-architecture-candidate.md).

## 6.4.32 (Build 80) — Installment Engine

- Окремий опційний підтверджений залишок банківського графіка; активація лише з явною перевіркою суми й першої дати.
- Часткове та повне погашення, календар, місячний план, прогноз, експорт і відновлення графіка після відв’язування оплати.
- Нульові рядки зберігаються як доказ імпорту, не як списання. Старі графіки залишаються довідковими.
- Валідація активного графіка при читанні/записі/відновленні; захист від повторного імпорту архівного скриншота.
- 30 нових цільових перевірок, див. [деталі](docs/stable/build80-installment-engine.md).

## 6.4.31 (Build 79) — Test Foundation / перша декомпозиція

- Розділено `Finora.swift` на доменні моделі, Store, файловий документ, головний екран, рахунки, меню, бюджети, розстрочки, планування, налаштування та графік. Тіла декларацій перенесено без змін.
- Swift Package та XCTest компілюють спільні виробничі файли моделей і ledger-індексу; 8 сценаріїв. Старі shell-тести збережено.
- Модельні адаптери shell-тестів використовують цілі доменні файли замість вирізання з `Finora.swift`. Перевірка синтаксису рекурсивна.
- Формати бази, bundle ID, App Group, дизайн, фінансова поведінка та release gate без змін. Xcode/Simulator ще потрібні.

## 6.4.30 (Build 78) — накопичувальний RC, етапи 72–78

- Фінансовий валідатор перед публікацією прочитаної бази, мутацією та імпортом/відновленням; перевірка діапазонів, сукупного обсягу, дат та унікальності ідентифікаторів.
- Захист від невалідного переходу дати підписки; адресація платежу за ID та видом.
- Індекси фінансових даних не скидаються при записі лише appearance sidecar. Перевірка ревізії для фонової обробки залишається.
- Читання періодичної черги поза UI-актором; валідація UUID, суми, валюти, розміру файлу та символічних посилань; збереження непрохідних подій для повторної спроби.
- QA-фікстури винесено в DEBUG-файл, документацію організовано; старі скрипти збережено, щоб не пошкодити регресії.
- Перевірка фінансових меж у діагностиці; тест приватності підписки при відкритті з глобального пошуку; захист історії оплат і віджетів.
- Release gate перевіряє не лише статус команди Xcode, але й кількість фактично пройдених/пропущених/невдалих UI-тестів.
- Без нових фінансових функцій або змін погодженого дизайну. Не змінено формати локальних вкладень та шифрування Build 71.

## 6.4.23 (Build 71) — Storage & Recovery

Окремі файли чеків, SHA-256, міграція, переносні резервні копії, снапшоти з політикою збереження, карантин, єдиний workflow. [Деталі](docs/stable/build71-storage-recovery.md).

## 6.4.22 (Build 70) — Financial Consistency I

Цілісність зв’язків платежів, облік комісій, чисті та валові витрати, наскрізні фінансові регресії. [Деталі](docs/history/releases/FINAMI-6.4.22-STABILITY-UK.md).

## 6.4.21 (Build 69) і попередні

[Архів нотаток](docs/history/releases/), [історичні результати](docs/history/test-results/).
