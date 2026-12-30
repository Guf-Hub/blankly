// Blankly — логика без интерфейса: имена, строки, сочетания клавиш. Подключается и к приложению, и к тестам (test.sh).
import AppKit
import Carbon.HIToolbox

// MARK: - Строки

// Строки интерфейса: язык → ключ → текст. Английский — основной: ключи берутся из него, а если перевода нет, показывается он.
// Добавить язык: словарь ниже, строка в supportedLangs (Languages.swift), CFBundleLocalizations в build.sh,
// Resources/InfoPlist/<код>.lproj (текст запроса доступа к Finder).
// Переводы машинные, носителями языка не проверены.
let translations: [String: [String: String]] = [
    "en": [
        "base": "New File",
        "createIn": "Create in “%@”",
        "desktop": "Desktop",
        "folder": "New Folder",
        "settings": "Settings…",
        "quit": "Quit",
        "closeWin": "Close Window",
        "edit": "Edit",
        "undo": "Undo",
        "cut": "Cut",
        "copy": "Copy",
        "paste": "Paste",
        "selectAll": "Select All",
        "text": "Text",
        "askFolder": "Name of the new folder",
        "askFile": "Name of the new file",
        "askWhere": "Will be created in “%@”",
        "create": "Create",
        "cancel": "Cancel",
        "failTitle": "Couldn’t create “%@”",
        "failText": "You may not have permission to write to this folder.",
        "winTitle": "Blankly — Settings",
        "hotkey": "Shortcut:",
        "press": "Press shortcut…",
        "needMod": "Use ⌃ or ⌥",
        "busy": "Shortcut is used by another app",
        "language": "Language:",
        "fmtKeys": "Formats:",
        "fmtSetup": "Set Up…",
        "fmtTitle": "Blankly — Formats",
        "fmtHint": "Drag rows to set the order. For a shortcut, click a field and press\na combination with ⌃⌥: the file is created right away, just type a name.",
        "fmtClear": "Remove shortcut",
        "needCtrlOpt": "Use ⌃ and ⌥ together",
        "usedMenu": "Already used: Blankly menu",
        "usedFor": "Already used: %@",
        "usedSystem": "Used by macOS: Settings → Keyboard",
        "login": "Open at login",
        "loginFail": "Couldn’t change login item",
        "templatesInside": "New folder can’t be inside the current one",
        "myTemplates": "My Templates",
        "updateAvail": "Version %@ is available — update",
        "checkNow": "Check for Updates…",
        "finderRow": "Finder right-click: %@",
        "on": "on",
        "off": "off",
        "finderBtn": "Turn On…",
        "checkUpdates": "Check for updates daily",
        "templatesBtn": "Templates Folder…",
        "templatesHint": "Put any file there — it shows up in the menu\nand new files are copies of it.",
        // formats
        "colShow": "Show",
        "colKey": "Shortcut",
        "colOpen": "Open in…",
        "fmtLast": "At least one item must stay visible",
        "openFail": "App not changed: you declined in the macOS prompt or it was refused.",
        // creation
        "openAfter": "Open file right after creating",
        "fromClip": "From Clipboard…",
        "clipName": "From Clipboard",
        "renameFinder": "Don't ask for a name — rename in Finder",
        "templatesChange": "Change…",
        "tipOpenHtml": "Browsers only: macOS makes the chosen one your default web browser too.",
        "tipTemplatesChange": "Pick another templates folder, for example in iCloud Drive. Your templates are copied there.",
        "tipRename": "Creates the file at once and starts renaming it in Finder. Needs the Accessibility permission.",
        "tipKey": "Click and press Control + Option + a key. The shortcut creates this file right away, without the menu.",
        "tipOpen": "The app macOS opens this file type with.",
    ],
    "ru": [
        "base": "Новый файл",
        "createIn": "Создать в «%@»",
        "desktop": "Рабочий стол",
        "folder": "Новая папка",
        "settings": "Настройки…",
        "quit": "Выйти",
        "closeWin": "Закрыть окно",
        "edit": "Правка",
        "undo": "Отменить",
        "cut": "Вырезать",
        "copy": "Скопировать",
        "paste": "Вставить",
        "selectAll": "Выбрать все",
        "text": "Текст",
        "askFolder": "Имя новой папки",
        "askFile": "Имя нового файла",
        "askWhere": "Будет создано в «%@»",
        "create": "Создать",
        "cancel": "Отмена",
        "failTitle": "Не удалось создать «%@»",
        "failText": "Возможно, в эту папку нельзя записывать.",
        "winTitle": "Blankly — настройки",
        "hotkey": "Сочетание клавиш:",
        "press": "Нажмите сочетание…",
        "needMod": "Нужна клавиша ⌃ или ⌥",
        "busy": "Сочетание занято другой программой",
        "language": "Язык:",
        "fmtKeys": "Форматы:",
        "fmtSetup": "Настроить…",
        "fmtTitle": "Blankly — форматы",
        "fmtHint": "Перетащите строки, чтобы задать порядок. Для клавиши нажмите на поле\nи сочетание с ⌃⌥: файл создастся сразу, останется ввести имя.",
        "fmtClear": "Убрать сочетание",
        "needCtrlOpt": "Нужны ⌃ и ⌥ вместе",
        "usedMenu": "Уже занято: меню Blankly",
        "usedFor": "Уже занято: %@",
        "usedSystem": "Занято в macOS: Настройки → Клавиатура",
        "login": "Запускать при входе в систему",
        "loginFail": "Не удалось изменить автозапуск",
        "templatesInside": "Новая папка не может быть внутри текущей",
        "myTemplates": "Мои шаблоны",
        "updateAvail": "Доступна версия %@ — обновить",
        "checkNow": "Проверить обновления…",
        "finderRow": "Правый клик в Finder: %@",
        "on": "включён",
        "off": "выключен",
        "finderBtn": "Включить…",
        "checkUpdates": "Проверять обновления раз в день",
        "templatesBtn": "Папка шаблонов…",
        "templatesHint": "Положите туда любой файл — он появится в меню,\nа новый файл будет его копией.",
        // formats
        "colShow": "Показывать",
        "colKey": "Клавиша",
        "colOpen": "Открывать в…",
        "fmtLast": "Хотя бы один пункт должен остаться",
        "openFail": "Программа не изменена: вы отказались в окне macOS или она не разрешила.",
        // creation
        "openAfter": "Открывать файл сразу после создания",
        "fromClip": "Из буфера обмена…",
        "clipName": "Из буфера",
        "renameFinder": "Не спрашивать имя — переименовать в Finder",
        "templatesChange": "Изменить…",
        "tipOpenHtml": "Только браузеры: macOS сделает выбранный ещё и браузером по умолчанию.",
        "tipTemplatesChange": "Выбрать другую папку для шаблонов, например в iCloud Drive. Шаблоны скопируются туда.",
        "tipRename": "Файл создаётся сразу, и Finder начинает его переименовывать. Нужно разрешение «Универсальный доступ».",
        "tipKey": "Нажмите и введите Control + Option + клавишу. Сочетание создаст этот файл сразу, без меню.",
        "tipOpen": "Программа, в которой macOS открывает этот тип файлов.",
    ],
    "de": [
        "base": "Neue Datei",
        "createIn": "In „%@“ erstellen",
        "desktop": "Schreibtisch",
        "folder": "Neuer Ordner",
        "settings": "Einstellungen …",
        "quit": "Beenden",
        "closeWin": "Fenster schließen",
        "edit": "Bearbeiten",
        "undo": "Widerrufen",
        "cut": "Ausschneiden",
        "copy": "Kopieren",
        "paste": "Einfügen",
        "selectAll": "Alles auswählen",
        "text": "Text",
        "askFolder": "Name des neuen Ordners",
        "askFile": "Name der neuen Datei",
        "askWhere": "Wird in „%@“ erstellt",
        "create": "Erstellen",
        "cancel": "Abbrechen",
        "failTitle": "„%@“ konnte nicht erstellt werden",
        "failText": "Möglicherweise haben Sie keine Schreibrechte für diesen Ordner.",
        "winTitle": "Blankly — Einstellungen",
        "hotkey": "Tastenkürzel:",
        "press": "Tastenkürzel drücken …",
        "needMod": "⌃ oder ⌥ verwenden",
        "busy": "Tastenkürzel wird von einem anderen Programm verwendet",
        "language": "Sprache:",
        "fmtKeys": "Formate:",
        "fmtSetup": "Einrichten …",
        "fmtTitle": "Blankly — Formate",
        "fmtHint": "Zeilen ziehen, um die Reihenfolge festzulegen. Für ein Tastenkürzel ein Feld anklicken\nund ⌃⌥ mit einer Taste drücken: Die Datei wird sofort erstellt, nur der Name fehlt noch.",
        "fmtClear": "Tastenkürzel entfernen",
        "needCtrlOpt": "⌃ und ⌥ zusammen verwenden",
        "usedMenu": "Bereits belegt: Blankly-Menü",
        "usedFor": "Bereits belegt: %@",
        "usedSystem": "Von macOS belegt: Einstellungen → Tastatur",
        "login": "Beim Anmelden öffnen",
        "loginFail": "Anmeldeobjekt konnte nicht geändert werden",
        "templatesInside": "Neuer Ordner darf nicht im aktuellen liegen",
        "myTemplates": "Meine Vorlagen",
        "updateAvail": "Version %@ verfügbar – aktualisieren",
        "checkNow": "Nach Updates suchen …",
        "finderRow": "Rechtsklick im Finder: %@",
        "on": "aktiviert",
        "off": "deaktiviert",
        "finderBtn": "Aktivieren …",
        "checkUpdates": "Täglich nach Updates suchen",
        "templatesBtn": "Vorlagenordner …",
        "templatesHint": "Legen Sie dort eine beliebige Datei ab – sie erscheint\nim Menü, neue Dateien sind Kopien davon.",
        // formats
        "colShow": "Anzeigen",
        "colKey": "Tastenkürzel",
        "colOpen": "Öffnen mit …",
        "fmtLast": "Mindestens ein Eintrag muss sichtbar bleiben",
        "openFail": "Programm nicht geändert: Die Änderung wurde im macOS-Dialog abgelehnt oder verweigert.",
        // creation
        "openAfter": "Datei nach dem Erstellen sofort öffnen",
        "fromClip": "Aus der Zwischenablage …",
        "clipName": "Aus Zwischenablage",
        "renameFinder": "Nicht nach Namen fragen — im Finder umbenennen",
        "templatesChange": "Ändern…",
        "tipOpenHtml": "Nur Browser: macOS macht den gewählten auch zum Standard-Webbrowser.",
        "tipTemplatesChange": "Einen anderen Vorlagenordner wählen, zum Beispiel in iCloud Drive. Ihre Vorlagen werden dorthin kopiert.",
        "tipRename": "Erstellt die Datei sofort und startet die Umbenennung im Finder. Benötigt die Berechtigung „Bedienungshilfen“.",
        "tipKey": "Klicken und Control + Option + eine Taste drücken. Der Kurzbefehl erstellt diese Datei sofort, ohne Menü.",
        "tipOpen": "Die App, mit der macOS diesen Dateityp öffnet.",
    ],
    "fr": [
        "base": "Nouveau fichier",
        "createIn": "Créer dans « %@ »",
        "desktop": "Bureau",
        "folder": "Nouveau dossier",
        "settings": "Réglages…",
        "quit": "Quitter",
        "closeWin": "Fermer la fenêtre",
        "edit": "Édition",
        "undo": "Annuler",
        "cut": "Couper",
        "copy": "Copier",
        "paste": "Coller",
        "selectAll": "Tout sélectionner",
        "text": "Texte",
        "askFolder": "Nom du nouveau dossier",
        "askFile": "Nom du nouveau fichier",
        "askWhere": "Sera créé dans « %@ »",
        "create": "Créer",
        "cancel": "Annuler",
        "failTitle": "Impossible de créer « %@ »",
        "failText": "Vous n’avez peut-être pas l’autorisation d’écrire dans ce dossier.",
        "winTitle": "Blankly — Réglages",
        "hotkey": "Raccourci :",
        "press": "Appuyez sur un raccourci…",
        "needMod": "Utilisez ⌃ ou ⌥",
        "busy": "Raccourci utilisé par une autre app",
        "language": "Langue :",
        "fmtKeys": "Formats :",
        "fmtSetup": "Configurer…",
        "fmtTitle": "Blankly — Formats",
        "fmtHint": "Faites glisser les lignes pour définir l’ordre. Pour un raccourci, cliquez sur un champ\net appuyez sur ⌃⌥ avec une touche : le fichier est créé aussitôt, il reste à saisir le nom.",
        "fmtClear": "Supprimer le raccourci",
        "needCtrlOpt": "Utilisez ⌃ et ⌥ ensemble",
        "usedMenu": "Déjà utilisé : menu Blankly",
        "usedFor": "Déjà utilisé : %@",
        "usedSystem": "Utilisé par macOS : Réglages → Clavier",
        "login": "Ouvrir à l’ouverture de session",
        "loginFail": "Impossible de modifier l’élément d’ouverture",
        "templatesInside": "Le nouveau dossier ne peut pas être dans l’actuel",
        "myTemplates": "Mes modèles",
        "updateAvail": "La version %@ est disponible — mettre à jour",
        "checkNow": "Rechercher les mises à jour…",
        "finderRow": "Clic droit dans le Finder : %@",
        "on": "activé",
        "off": "désactivé",
        "finderBtn": "Activer…",
        "checkUpdates": "Rechercher les mises à jour chaque jour",
        "templatesBtn": "Dossier des modèles…",
        "templatesHint": "Placez-y n’importe quel fichier : il apparaît\ndans le menu et les nouveaux fichiers en sont des copies.",
        // formats
        "colShow": "Afficher",
        "colKey": "Raccourci",
        "colOpen": "Ouvrir avec…",
        "fmtLast": "Au moins un élément doit rester visible",
        "openFail": "App non modifiée : vous avez refusé dans la fenêtre macOS ou la modification a été refusée.",
        // creation
        "openAfter": "Ouvrir le fichier juste après sa création",
        "fromClip": "Depuis le presse-papiers…",
        "clipName": "Depuis le presse-papiers",
        "renameFinder": "Nommer directement dans le Finder",
        "templatesChange": "Modifier…",
        "tipOpenHtml": "Navigateurs uniquement : macOS en fait aussi votre navigateur par défaut.",
        "tipTemplatesChange": "Choisir un autre dossier de modèles, par exemple dans iCloud Drive. Vos modèles y sont copiés.",
        "tipRename": "Crée le fichier tout de suite et lance le renommage dans le Finder. Nécessite l’autorisation Accessibilité.",
        "tipKey": "Cliquez puis appuyez sur Contrôle + Option + une touche. Le raccourci crée ce fichier directement, sans menu.",
        "tipOpen": "L’app avec laquelle macOS ouvre ce type de fichier.",
    ],
    "es": [
        "base": "Nuevo archivo",
        "createIn": "Crear en «%@»",
        "desktop": "Escritorio",
        "folder": "Nueva carpeta",
        "settings": "Ajustes…",
        "quit": "Salir",
        "closeWin": "Cerrar ventana",
        "edit": "Edición",
        "undo": "Deshacer",
        "cut": "Cortar",
        "copy": "Copiar",
        "paste": "Pegar",
        "selectAll": "Seleccionar todo",
        "text": "Texto",
        "askFolder": "Nombre de la nueva carpeta",
        "askFile": "Nombre del nuevo archivo",
        "askWhere": "Se creará en «%@»",
        "create": "Crear",
        "cancel": "Cancelar",
        "failTitle": "No se pudo crear «%@»",
        "failText": "Puede que no tengas permiso para escribir en esta carpeta.",
        "winTitle": "Blankly — Ajustes",
        "hotkey": "Atajo:",
        "press": "Pulsa un atajo…",
        "needMod": "Usa ⌃ o ⌥",
        "busy": "Atajo en uso por otra app",
        "language": "Idioma:",
        "fmtKeys": "Formatos:",
        "fmtSetup": "Configurar…",
        "fmtTitle": "Blankly — Formatos",
        "fmtHint": "Arrastra las filas para definir el orden. Para un atajo, haz clic en un campo y pulsa\n⌃⌥ con una tecla: el archivo se crea al instante, solo falta escribir el nombre.",
        "fmtClear": "Quitar atajo",
        "needCtrlOpt": "Usa ⌃ y ⌥ juntas",
        "usedMenu": "Ya en uso: menú de Blankly",
        "usedFor": "Ya en uso: %@",
        "usedSystem": "En uso por macOS: Ajustes → Teclado",
        "login": "Abrir al iniciar sesión",
        "loginFail": "No se pudo cambiar el elemento de inicio",
        "templatesInside": "La nueva carpeta no puede estar en la actual",
        "myTemplates": "Mis plantillas",
        "updateAvail": "Versión %@ disponible — actualizar",
        "checkNow": "Buscar actualizaciones…",
        "finderRow": "Clic derecho en el Finder: %@",
        "on": "activado",
        "off": "desactivado",
        "finderBtn": "Activar…",
        "checkUpdates": "Buscar actualizaciones a diario",
        "templatesBtn": "Carpeta de plantillas…",
        "templatesHint": "Coloca ahí cualquier archivo: aparecerá en el menú\ny los archivos nuevos serán copias suyas.",
        // formats
        "colShow": "Mostrar",
        "colKey": "Atajo",
        "colOpen": "Abrir con…",
        "fmtLast": "Debe quedar visible al menos un elemento",
        "openFail": "App no cambiada: se rechazó en el aviso de macOS o no se permitió.",
        // creation
        "openAfter": "Abrir el archivo justo después de crearlo",
        "fromClip": "Desde el portapapeles…",
        "clipName": "Desde el portapapeles",
        "renameFinder": "No pedir nombre: renombrar en el Finder",
        "templatesChange": "Cambiar…",
        "tipOpenHtml": "Solo navegadores: macOS también lo convierte en tu navegador predeterminado.",
        "tipTemplatesChange": "Elegir otra carpeta de plantillas, por ejemplo en iCloud Drive. Tus plantillas se copian allí.",
        "tipRename": "Crea el archivo al instante y empieza a renombrarlo en el Finder. Necesita el permiso de Accesibilidad.",
        "tipKey": "Haz clic y pulsa Control + Opción + una tecla. El atajo crea este archivo al instante, sin menú.",
        "tipOpen": "La app con la que macOS abre este tipo de archivo.",
    ],
    "zh-Hans": [
        "base": "新建文件",
        "createIn": "在“%@”中创建",
        "desktop": "桌面",
        "folder": "新建文件夹",
        "settings": "设置…",
        "quit": "退出",
        "closeWin": "关闭窗口",
        "edit": "编辑",
        "undo": "撤销",
        "cut": "剪切",
        "copy": "拷贝",
        "paste": "粘贴",
        "selectAll": "全选",
        "text": "文本",
        "askFolder": "新文件夹的名称",
        "askFile": "新文件的名称",
        "askWhere": "将创建在“%@”中",
        "create": "创建",
        "cancel": "取消",
        "failTitle": "无法创建“%@”",
        "failText": "你可能没有此文件夹的写入权限。",
        "winTitle": "Blankly — 设置",
        "hotkey": "快捷键：",
        "press": "请按下快捷键…",
        "needMod": "请使用 ⌃ 或 ⌥",
        "busy": "快捷键已被其他 App 占用",
        "language": "语言：",
        "fmtKeys": "格式：",
        "fmtSetup": "自定…",
        "fmtTitle": "Blankly — 格式",
        "fmtHint": "拖动行以设置顺序。要设置快捷键，请点按输入框，\n再按下 ⌃⌥ 加一个键：文件会立即创建，只需输入名称。",
        "fmtClear": "移除快捷键",
        "needCtrlOpt": "请同时使用 ⌃ 和 ⌥",
        "usedMenu": "已被占用：Blankly 菜单",
        "usedFor": "已被占用：%@",
        "usedSystem": "已被 macOS 占用：设置 → 键盘",
        "login": "登录时打开",
        "loginFail": "无法更改登录项",
        "templatesInside": "新文件夹不能位于当前文件夹内",
        "myTemplates": "我的模板",
        "updateAvail": "版本 %@ 可用 — 更新",
        "checkNow": "检查更新…",
        "finderRow": "访达右键菜单：%@",
        "on": "已开启",
        "off": "已关闭",
        "finderBtn": "开启…",
        "checkUpdates": "每天检查更新",
        "templatesBtn": "模板文件夹…",
        "templatesHint": "把任意文件放进去，它就会出现在菜单中，\n新建的文件就是它的副本。",
        // formats
        "colShow": "显示",
        "colKey": "快捷键",
        "colOpen": "打开方式…",
        "fmtLast": "至少要保留一个可见项目",
        "openFail": "未更改 App：你在 macOS 提示中拒绝了，或系统拒绝了更改。",
        // creation
        "openAfter": "创建后立即打开文件",
        "fromClip": "来自剪贴板…",
        "clipName": "来自剪贴板",
        "renameFinder": "不询问名称，直接在访达中重命名",
        "templatesChange": "更改…",
        "tipOpenHtml": "仅限浏览器：macOS 也会将所选浏览器设为默认浏览器。",
        "tipTemplatesChange": "选择其他模板文件夹，例如 iCloud 云盘中的文件夹。现有模板会复制到那里。",
        "tipRename": "立即创建文件，并在访达中开始重命名。需要“辅助功能”权限。",
        "tipKey": "点按后按下 Control + Option + 一个键。该快捷键会直接创建此文件，无需菜单。",
        "tipOpen": "macOS 用来打开此类文件的应用。",
    ],
    "ja": [
        "base": "新規ファイル",
        "createIn": "“%@”に作成",
        "desktop": "デスクトップ",
        "folder": "新規フォルダ",
        "settings": "設定…",
        "quit": "終了",
        "closeWin": "ウインドウを閉じる",
        "edit": "編集",
        "undo": "取り消す",
        "cut": "カット",
        "copy": "コピー",
        "paste": "ペースト",
        "selectAll": "すべてを選択",
        "text": "テキスト",
        "askFolder": "新規フォルダの名前",
        "askFile": "新規ファイルの名前",
        "askWhere": "“%@”に作成されます",
        "create": "作成",
        "cancel": "キャンセル",
        "failTitle": "“%@”を作成できませんでした",
        "failText": "このフォルダに書き込む権限がない可能性があります。",
        "winTitle": "Blankly — 設定",
        "hotkey": "ショートカット:",
        "press": "ショートカットを押してください…",
        "needMod": "⌃ または ⌥ を使用してください",
        "busy": "ショートカットは別のアプリで使用されています",
        "language": "言語:",
        "fmtKeys": "フォーマット:",
        "fmtSetup": "カスタマイズ…",
        "fmtTitle": "Blankly — フォーマット",
        "fmtHint": "行をドラッグして順序を変更します。ショートカットは、フィールドをクリックして\n⌃⌥ とキーを押して設定します。ファイルがすぐに作成され、名前を入力するだけです。",
        "fmtClear": "ショートカットを削除",
        "needCtrlOpt": "⌃ と ⌥ を同時に使用してください",
        "usedMenu": "使用済み: Blankly のメニュー",
        "usedFor": "使用済み: %@",
        "usedSystem": "macOS で使用中: 設定 → キーボード",
        "login": "ログイン時に開く",
        "loginFail": "ログイン項目を変更できませんでした",
        "templatesInside": "新しいフォルダは現在のフォルダ内に置けません",
        "myTemplates": "マイテンプレート",
        "updateAvail": "バージョン %@ が利用可能 — アップデート",
        "checkNow": "アップデートを確認…",
        "finderRow": "Finder の右クリック: %@",
        "on": "オン",
        "off": "オフ",
        "finderBtn": "オンにする…",
        "checkUpdates": "毎日アップデートを確認",
        "templatesBtn": "テンプレートフォルダ…",
        "templatesHint": "任意のファイルを入れると、メニューに表示され、\n新規ファイルはそのコピーになります。",
        // formats
        "colShow": "表示",
        "colKey": "ショートカット",
        "colOpen": "開くアプリ…",
        "fmtLast": "少なくとも 1 つの項目を表示したままにする必要があります",
        "openFail": "アプリは変更されませんでした。macOS の確認で拒否したか、変更が拒否されました。",
        // creation
        "openAfter": "作成後すぐにファイルを開く",
        "fromClip": "クリップボードから…",
        "clipName": "クリップボードから",
        "renameFinder": "名前を尋ねずに Finder で名前を変更",
        "templatesChange": "変更…",
        "tipOpenHtml": "ブラウザのみ：選んだブラウザは macOS のデフォルトの Web ブラウザにもなります。",
        "tipTemplatesChange": "別のテンプレートフォルダを選びます（例：iCloud Drive 内）。今のテンプレートはそこにコピーされます。",
        "tipRename": "ファイルをすぐに作成し、Finder で名前の変更を始めます。「アクセシビリティ」の許可が必要です。",
        "tipKey": "クリックして Control + Option + キーを押します。このショートカットでメニューなしでファイルを作成します。",
        "tipOpen": "macOS がこの種類のファイルを開くアプリ。",
    ],
]

// Нет перевода — английский. Нет и английской строки — сам ключ (видно в интерфейсе, не падает).
func L(_ k: String, _ lang: String) -> String { translations[lang]?[k] ?? translations["en"]?[k] ?? k }

// MARK: - Форматы

// Ширина столбцов окна «Форматы» (SettingsWindow.swift); Tests/LayoutTests.swift проверяет, что самые длинные названия на всех языках влезают.
let fmtShowColumnWidth: CGFloat = 88
let fmtNameColumnWidth: CGFloat = 220
let fmtKeyColumnWidth: CGFloat = 154 // кнопка 124 + крестик 26
let fmtOpenColumnWidth: CGFloat = 230

struct Format { let ext: String; let title: String }
func formatGroups(lang: String) -> [[Format]] {
    FormatList.groups(text: L("text", lang)).map { $0.map { Format(ext: $0.ext, title: $0.title) } }
}

// Пункты меню в нужном порядке: папка ("") и форматы с номером группы (для разделителей).
// available — есть ли чем открыть; hidden/order — из настроек (FormatPrefs).
func menuFormats(lang: String, order: [String], hidden: [String], available: (String) -> Bool)
    -> (all: [(format: Format, group: Int)], shown: [(format: Format, group: Int)]) {
    let r = FormatPrefs.menuItems(groups: FormatList.groups(text: L("text", lang)), folder: L("folder", lang),
                                  order: order, hidden: hidden, available: available)
    func wrap(_ items: [FormatPrefs.Item]) -> [(format: Format, group: Int)] { items.map { (Format(ext: $0.ext, title: $0.title), $0.group) } }
    return (wrap(r.ordered), wrap(r.shown))
}

// Название формата для подсказок: "" — папка
func formatTitle(_ ext: String, lang: String) -> String {
    ext.isEmpty ? L("folder", lang) : formatGroups(lang: lang).joined().first(where: { $0.ext == ext })?.title ?? ext
}

// Встроенные файлы пустые; у html — заготовка HTML5, у rtf — заголовок, у скриптов и разметки — FormatList.starter.
func starterText(_ ext: String, lang: String) -> String {
    // пустой RTF без заголовка TextEdit не откроет как документ с оформлением
    if ext == "rtf" { return "{\\rtf1\\ansi\\ansicpg1252\\cocoartf2\n{\\fonttbl\\f0\\fswiss Helvetica;}\n\\f0\\fs24\n}\n" }
    guard ext == "html" else { return FormatList.starter(ext) ?? "" }
    return """
    <!DOCTYPE html>
    <html lang="\(lang)">
    <head>
        <meta charset="UTF-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <title>Document</title>
    </head>
    <body>

    </body>
    </html>

    """
}

// MARK: - Имена

// Обычная папка. Пакет (.rtfd и т. п. — папка, которую Finder показывает файлом) — не папка:
// у него есть расширение и программа, которая его открывает
func isFolder(_ url: URL) -> Bool {
    let r = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
    return r?.isDirectory == true && r?.isPackage != true
}

// Новый файл с данными. Не вышло — недописанное (например, при полном диске) убираем;
// занятое имя не трогаем: там чужой файл.
func writeNewFile(_ data: Data, to url: URL, executable: Bool = false) throws {
    do {
        try data.write(to: url, options: .withoutOverwriting)
        if executable { try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path) }
    } catch let e as CocoaError where e.code == .fileWriteFileExists {
        throw e
    } catch {
        try? FileManager.default.removeItem(at: url)
        throw error
    }
}

// Свободное имя: «Имя.ext», «Имя 1.ext», … (ext пустой — для папки)
func freeURL(in dir: URL, base: String, ext: String) -> URL {
    let suffix = ext.isEmpty ? "" : ".\(ext)"
    var url = dir.appendingPathComponent(base + suffix)
    var n = 1
    while FileManager.default.fileExists(atPath: url.path) {
        url = dir.appendingPathComponent("\(base) \(n)\(suffix)")
        n += 1
    }
    return url
}

// «/» и «:» в имени файла недопустимы (путь) — заменяем дефисом
func noPathChars(_ s: String) -> String {
    s.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
}

// Имя из поля ввода → безопасное имя файла без расширения
func cleanBase(_ typed: String, ext: String, fallback: String) -> String {
    var s = typed.trimmingCharacters(in: .whitespacesAndNewlines)
    if !ext.isEmpty, s.lowercased().hasSuffix("." + ext) {
        // «Заметки .txt» → «Заметки», а не «Заметки »
        s = String(s.dropLast(ext.count + 1)).trimmingCharacters(in: .whitespaces)
    }
    s = noPathChars(s)
    while s.hasPrefix(".") { s.removeFirst() } // не делаем скрытые файлы
    return s.isEmpty ? fallback : s
}

// MARK: - Шаблоны: переменные

// {date} → 2026-11-05, {time} → 14-30, {name} → введённое имя.
// rtf — текст RTF: там скобки записаны как \{date\}, а имя должно быть в кодах RTF (rtfEscaped).
func fillVars(_ s: String, name: String, now: Date = Date(), rtf: Bool = false) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    let date = f.string(from: now)
    f.dateFormat = "HH-mm"
    let time = f.string(from: now)
    let (open, close) = rtf ? ("\\{", "\\}") : ("{", "}")
    return s.replacingOccurrences(of: open + "date" + close, with: date)
        .replacingOccurrences(of: open + "time" + close, with: time)
        .replacingOccurrences(of: open + "name" + close, with: rtf ? rtfEscaped(name) : name)
}

// Текст для вставки в RTF: \ { } экранируем, не-ASCII — кодом \uN в своей группе ({\uc0\uN }),
// чтобы настройка \uc0 не задела остальной документ
func rtfEscaped(_ s: String) -> String {
    s.utf16.map { u -> String in
        switch u {
        case 0x5C: return "\\\\"
        case 0x7B: return "\\{"
        case 0x7D: return "\\}"
        case 0..<0x80: return String(UnicodeScalar(UInt8(u)))
        default: return "{\\uc0\\u\(Int16(bitPattern: u)) }"
        }
    }.joined()
}

// Файлы шаблона крупнее этого копируются как есть, без подстановки переменных
let maxFillSize = 1 << 20

// Содержимое файла-шаблона: текст в utf-8 (без нулевых байтов) подставляем, остальное — как есть
func fillData(_ data: Data, name: String, now: Date = Date(), rtf: Bool = false) -> Data {
    guard !data.contains(0), let text = String(data: data, encoding: .utf8) else { return data }
    return Data(fillVars(text, name: name, now: now, rtf: rtf).utf8)
}

// Dot-шаблон (.env, .gitignore, .vscode): имя с точкой в начале и есть суть, новый файл получает его целиком
func isDotTemplate(_ url: URL) -> Bool { url.lastPathComponent.hasPrefix(".") }

// Имя для freeURL: .env → (".env", ""), .env.local → (".env", "local"), папка .vscode → (".vscode", "").
// Занятое имя freeURL нумерует: «.env 1», «.env 1.local»
func splitDotName(_ name: String, folder: Bool) -> (base: String, ext: String) {
    let ext = folder ? "" : (name as NSString).pathExtension
    return (ext.isEmpty ? name : (name as NSString).deletingPathExtension, ext)
}

// Имя из окна для dot-шаблона: точку в начале оставляем (cleanBase её срезает); пусто или одни точки — имя шаблона
func cleanDotName(_ typed: String, fallback: String) -> String {
    let s = noPathChars(typed.trimmingCharacters(in: .whitespacesAndNewlines))
    return s.allSatisfy { $0 == "." } ? fallback : s
}

// Служебное в папке шаблонов: не шаблоны, хоть и начинаются с точки.
// .icloud — файл iCloud Drive, ещё не скачанный на этот мак; .git — папка шаблонов под git
private func isSystemJunk(_ name: String) -> Bool {
    [".DS_Store", ".localized", ".git", ".Trash", ".Trashes"].contains(name) || name.hasPrefix("._") || name.hasSuffix(".icloud")
}

// Скрытое флагом Finder (не dot-имя) в шаблоны не берём, dot-файлы — берём
private func isTemplateCandidate(_ url: URL) -> Bool {
    let name = url.lastPathComponent
    if name.hasPrefix(".") { return !isSystemJunk(name) }
    return (try? url.resourceValues(forKeys: [.isHiddenKey]).isHidden) != true
}

// Всё, что в папке может быть шаблоном (без служебного); общий отбор для списка и переноса папки («Изменить…»)
func templateCandidates(in dir: URL) -> [URL] {
    ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).filter(isTemplateCandidate)
}

// dir лежит внутри parent (в том числе по ссылке): сравнивает сама файловая система, а не строки путей
func isInside(_ dir: URL, of parent: URL) -> Bool {
    var r = FileManager.URLRelationship.other
    try? FileManager.default.getRelationship(&r, ofDirectoryAt: parent, toItemAt: dir.resolvingSymlinksInPath())
    return r == .contains
}

// Шаблоны в папке: папки, файлы с расширением и dot-файлы, по имени. Ссылка (symlink) на файл или папку — тоже шаблон:
// в списке она уже раскрыта, поэтому копируется то, на что ссылается.
func templateItems(in dir: URL) -> [URL] {
    templateCandidates(in: dir)
        .map { $0.resolvingSymlinksInPath() }
        .filter {
            let r = try? $0.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey])
            return r?.isDirectory == true || (r?.isRegularFile == true && (!$0.pathExtension.isEmpty || isDotTemplate($0)))
        }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
}

// Копия шаблона (файл или папка целиком) в dst; в папке подставляем и имена внутри.
// Не вышло — недоделанную копию убираем. Если dst уже занят (успели создать между выбором имени и копией),
// копия не начинается и чужое не трогаем.
func copyTemplate(from src: URL, to dst: URL, name: String, now: Date = Date()) throws {
    var started = false
    do {
        try copyTemplateItem(from: src, to: dst, name: name, now: now, started: &started)
    } catch {
        if started { try? FileManager.default.removeItem(at: dst) }
        throw error
    }
}

// started — dst создан нами: первая операция (создать папку или скопировать файл) прошла
private func copyTemplateItem(from src: URL, to dst: URL, name: String, now: Date, started: inout Bool) throws {
    let fm = FileManager.default
    // символическую ссылку копируем как ссылку: не заходим в неё (петля) и не пишем через неё в чужой файл
    if (try? src.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true {
        try fm.copyItem(at: src, to: dst)
        started = true
        return
    }
    var isDir: ObjCBool = false
    fm.fileExists(atPath: src.path, isDirectory: &isDir)
    if isDir.boolValue {
        try copyTemplateFolder(from: src, to: dst, name: name, now: now, started: &started)
    } else {
        try copyTemplateFile(from: src, to: dst, name: name, now: now, started: &started)
    }
}

private func copyTemplateFolder(from src: URL, to dst: URL, name: String, now: Date, started: inout Bool) throws {
    let fm = FileManager.default
    try fm.createDirectory(at: dst, withIntermediateDirectories: false)
    started = true
    let items = try fm.contentsOfDirectory(at: src, includingPropertiesForKeys: nil)
    for item in items where item.lastPathComponent != ".DS_Store" {
        var inner = false // внутри своей папки: убирать будет верхний вызов
        try copyTemplateItem(from: item, to: dst.appendingPathComponent(templateChildName(item, name: name, now: now)),
                             name: name, now: now, started: &inner)
    }
}

// Имя файла внутри папки-шаблона с подставленными переменными; "/" из {name} не даёт уйти в подпапку
private func templateChildName(_ item: URL, name: String, now: Date) -> String {
    fillVars(item.lastPathComponent, name: name, now: now).replacingOccurrences(of: "/", with: "-")
}

private func copyTemplateFile(from src: URL, to dst: URL, name: String, now: Date, started: inout Bool) throws {
    try FileManager.default.copyItem(at: src, to: dst)
    started = true
    // переменные — только в небольших файлах: шаблон с {date} — это текст, а большой файл незачем читать в память
    guard ((try? src.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) <= maxFillSize else { return }
    let data = try Data(contentsOf: dst)
    let filled = fillData(data, name: name, now: now, rtf: dst.pathExtension.lowercased() == "rtf")
    if filled != data { try filled.write(to: dst) } // запись поверх сохраняет права файла
}

// Строка внутри "…" в AppleScript: экранируем \ и "
func appleScriptQuoted(_ s: String) -> String {
    s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
}

// MARK: - Ссылка от расширения Finder

enum LinkAction: Equatable {
    case menu(URL)                   // полное меню Blankly для папки
    case clipboard(URL)              // вставить буфер
    case create(URL, ext: String)    // сразу окно имени; ext "" — папка
}

// blankly://new?path=/папка[&ext=txt|folder|clipboard]. nil — чужая ссылка, нет такой папки или формат неизвестен:
// ссылку может открыть кто угодно, поэтому только известные форматы. isDir — есть ли такая папка.
func parseLink(_ url: URL, knownExts: [String], isDir: (String) -> Bool) -> LinkAction? {
    guard url.scheme == "blankly", url.host == "new" else { return nil }
    let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    let path = items.first(where: { $0.name == "path" })?.value ?? ""
    guard !path.isEmpty, isDir(path) else { return nil }
    let dir = URL(fileURLWithPath: path, isDirectory: true)
    guard let raw = items.first(where: { $0.name == "ext" })?.value else { return .menu(dir) }
    if raw == "clipboard" { return .clipboard(dir) }
    let ext = raw == "folder" ? "" : raw
    return ext.isEmpty || knownExts.contains(ext) ? .create(dir, ext: ext) : nil
}

// MARK: - Меню и таблицы

// Где открыть меню, чтобы оно целиком было на экране: у нижнего/правого края сдвигаем вверх/влево.
// dockReserve — сколько места снизу экрана оставить Доку, который прячется сам (в visibleFrame он не учтён); 0 — не нужно.
func menuOrigin(at p: NSPoint, menu size: NSSize, screen: NSRect, visible vis: NSRect, dockReserve: CGFloat) -> NSPoint {
    let bottom = dockReserve > 0 ? max(vis.minY, screen.minY + dockReserve) : vis.minY
    return NSPoint(x: max(min(p.x, vis.maxX - size.width), vis.minX),
                   y: min(max(p.y, bottom + size.height), vis.maxY))
}

// Перетаскивание строки таблицы: строка from встаёт над строкой to (to — как у NSTableView, от 0 до count)
func movingRow<T>(_ rows: [T], from: Int, to: Int) -> [T] {
    var r = rows
    let item = r.remove(at: from)
    r.insert(item, at: to > from ? to - 1 : to)
    return r
}

// MARK: - Буфер обмена

// Расширение для текста из буфера: JSON-объект или массив → json, HTML-документ → html, иначе txt
func clipboardExt(text: String) -> String {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let head = t.prefix(15).lowercased()
    if head.hasPrefix("<!doctype") || head.hasPrefix("<html") { return "html" }
    if t.hasPrefix("{") || t.hasPrefix("["),
       (try? JSONSerialization.jsonObject(with: Data(t.utf8))) != nil { return "json" }
    return "txt"
}

// MARK: - Сочетания клавиш

// Модификаторы в порядке, в котором macOS их пишет: Carbon (сочетания) ↔ NSEvent (меню) ↔ значок
let modifierTable: [(carbon: UInt32, flag: NSEvent.ModifierFlags, symbol: String)] = [
    (UInt32(controlKey), .control, "⌃"), (UInt32(optionKey), .option, "⌥"),
    (UInt32(shiftKey), .shift, "⇧"), (UInt32(cmdKey), .command, "⌘"),
]

func carbonMods(_ f: NSEvent.ModifierFlags) -> UInt32 {
    modifierTable.reduce(0) { f.contains($1.flag) ? $0 | $1.carbon : $0 }
}

func eventFlags(carbon m: UInt32) -> NSEvent.ModifierFlags {
    NSEvent.ModifierFlags(modifierTable.filter { m & $0.carbon != 0 }.map(\.flag))
}

let keyNames: [Int: String] = {
    var m: [Int: String] = [:]
    let letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".map(String.init)
    let codes = [kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G, kVK_ANSI_H,
                 kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N, kVK_ANSI_O, kVK_ANSI_P,
                 kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U, kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X,
                 kVK_ANSI_Y, kVK_ANSI_Z, kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
                 kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
    for (k, v) in zip(codes, letters) { m[k] = v }
    let fkeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12]
    for (i, k) in fkeys.enumerated() { m[k] = "F\(i + 1)" }
    m[kVK_Space] = "Space"; m[kVK_Return] = "↩"
    return m
}()

func shortcutText(code: UInt32, mods: UInt32) -> String {
    modifierTable.filter { mods & $0.carbon != 0 }.map(\.symbol).joined() + (keyNames[Int(code)] ?? "#\(code)")
}

// Заголовок кнопки сочетания формата: [код клавиши, модификаторы] или «—», если не задано
func shortcutTitle(_ k: [Int]?) -> String {
    guard let k, k.count == 2 else { return "—" }
    return shortcutText(code: UInt32(k[0]), mods: UInt32(k[1]))
}

// Включённое сочетание macOS из «Клавиатура → Сочетания клавиш» (скриншоты, Spotlight, язык ввода…).
// symbolic — словарь AppleSymbolicHotKeys; в тестах подставляем свой.
func systemShortcutTaken(code: UInt32, mods: UInt32, symbolic all: [String: Any]?) -> Bool {
    guard let all else { return false }
    for case let item as [String: Any] in all.values {
        guard (item["enabled"] as? Bool) == true,
              let p = (item["value"] as? [String: Any])?["parameters"] as? [Int], p.count == 3 else { continue }
        if UInt32(p[1]) == code && carbonMods(NSEvent.ModifierFlags(rawValue: UInt(p[2]))) == mods { return true }
    }
    return false
}

// Какой модификатор обязателен — ключ подсказки (nil — сочетание подходит).
// Главному — ⌃ или ⌥: с одной ⌘ (или ⌘⇧) оно отняло бы у всех программ их команды — ⌘C, ⌘⇧N в Finder.
// Формату — ⌃ и ⌥ вместе (см. shortcutConflict).
func missingModifier(_ mods: UInt32, owner: String) -> String? {
    let ctrlOpt = UInt32(controlKey | optionKey)
    if owner == "main" { return mods & ctrlOpt == 0 ? "needMod" : nil }
    return mods & ctrlOpt != ctrlOpt ? "needCtrlOpt" : nil
}

// Почему сочетание взять нельзя (nil — можно). owner — чьё сочетание меняем: "main" или расширение формата.
// Сочетания из меню других программ macOS узнать не даёт — поэтому для форматов требуем ⌃⌥.
func shortcutConflict(code: UInt32, mods: UInt32, owner: String, menu: (code: UInt32, mods: UInt32),
                      formatKeys: [String: [Int]], symbolic: [String: Any]?, lang: String) -> String? {
    if owner != "main" && code == menu.code && mods == menu.mods { return L("usedMenu", lang) }
    for (ext, k) in formatKeys where ext != owner && k == [Int(code), Int(mods)] {
        return String(format: L("usedFor", lang), formatTitle(ext, lang: lang))
    }
    if systemShortcutTaken(code: code, mods: mods, symbolic: symbolic) { return L("usedSystem", lang) }
    return nil
}
