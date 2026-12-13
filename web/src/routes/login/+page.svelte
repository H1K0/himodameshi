<!-- Страница входа: логин/пароль и Telegram. После успеха — сессия и редирект на главную. -->

<script lang="ts">
  import { onMount } from 'svelte';
  import { goto } from '$app/navigation';
  import { userProfile } from '#lib/store.svelte'; // Импортируем хранилище

  // ID бота для Telegram Login Widget (из переменных окружения)
  const TELEGRAM_BOT_ID = import.meta.env.VITE_TELEGRAM_BOT_ID ?? '';

  // Описание структуры данных, которые приходят от Telegram после успешной авторизации
  type TelegramUser = {
    id: number;
    first_name: string;
    last_name?: string;
    username?: string;
    photo_url?: string;
    auth_date: number;
    hash: string;
  };

  // --- Состояния страницы ---
  let login = $state('');       // Введенный логин
  let password = $state('');    // Введенный пароль
  let isLoading = $state(false); // Показывает "Вход..." на кнопке и блокирует поля
  let errorMessage = $state(''); // Текст ошибки для пользователя

  // --- Логика входа через Telegram (редирект) ---
  // Перенаправляет пользователя на страницу авторизации Telegram.
  // Мы используем редирект, а не iframe (iframe блокирует куки).
  function startTelegramLogin() {
    const params = new URLSearchParams({
      bot_id: TELEGRAM_BOT_ID,        // ID нашего бота
      origin: location.origin,        // Наш домен (для безопасности)
      request_access: 'write',        // Запрашиваем право писать в Telegram
      return_to: location.origin + location.pathname // Куда вернуть после входа
    });
    location.href = 'https://oauth.telegram.org/auth?' + params;
  }

  // Парсим ответ от Telegram из URL (хэш), если он есть.
  // Telegram возвращает данные в base64, мы их декодируем в JSON.
  function takeTelegramResult(): TelegramUser | null {
  // 1. Ищем в хэше адреса строку вида "#tgAuthResult=..."
  // Регулярное выражение ищет ключ tgAuthResult и захватывает всё, что идет после знака "="
  const match = location.hash.match(/[#?&]tgAuthResult=([A-Za-z0-9\-_=]*)$/);
  
  // 2. Если ничего не нашли — значит, пользователь зашел обычным способом (не с Telegram)
  if (!match) return null;
  
  // 3. Очищаем URL от длинного хэша. 
  // Это нужно, чтобы пользователь не видел странную строку в адресной строке и мог обновить страницу (F5), 
  // не отправив запрос на авторизацию повторно.
  history.replaceState(null, '', location.pathname + location.search);
  
  try {
    // 4. Декодируем base64 в JSON
    // 4.1. В base64 символы "+" и "/" могут заменяться на "-" и "_" (URL-safe base64). 
    //      Возвращаем их обратно, чтобы стандартный atob() смог прочитать строку.
    const b64 = match[1].replace(/-/g, '+').replace(/_/g, '/');
    
    // 4.2. atob() декодирует строку base64 в бинарную строку. 
    //      Так как в base64 длина строки должна быть кратна 4, мы добиваем её знаками "=" до нужной длины.
    //      Uint8Array.from() превращает бинарную строку в массив байтов.
    const bytes = Uint8Array.from(atob(b64.padEnd(Math.ceil(b64.length / 4) * 4, '=')), (c) => c.charCodeAt(0));
    
    // 4.3. TextDecoder().decode(bytes) превращает байты в нормальную строку (UTF-8), 
    //      а JSON.parse() превращает строку в JavaScript-объект.
    const data = JSON.parse(new TextDecoder().decode(bytes));
    
    // 5. Проверяем, что данные не пустые и содержат обязательные поля id и hash
    return data && data.id && data.hash ? data : null;
  } catch {
    // 6. Если что-то пошло не так (битая строка, не JSON) — возвращаем null
    return null;
  }
}

  onMount(() => {
  // Вызываем функцию, которая пытается достать данные Telegram из URL
  const tg = takeTelegramResult();
  
  // Если данные есть — отправляем их на сервер для проверки.
  // Сервер проверит подпись (hash) и, если всё ок, откроет сессию.
  if (tg) handleTelegram(tg);
});

  // Вспомогательная функция для чтения кода ошибки из ответа API
  async function problemCode(response: Response): Promise<string> {
    try {
      return (await response.json()).code ?? '';
    } catch {
      return '';
    }
  }

  // Применяем данные сессии к глобальному хранилищу
  function applySession(user: any, tg?: TelegramUser | null) {
    userProfile.username = user.nickname;
    userProfile.firstName = tg?.first_name ?? '';
    userProfile.lastName = tg?.last_name ?? '';
    userProfile.isTelegramLinked = Boolean(user.telegram) || Boolean(tg);
    userProfile.isAuthenticated = true;
  }

  // Отправляет данные от Telegram на сервер для проверки подписи и открытия сессии
async function handleTelegram(tg: TelegramUser) {
  errorMessage = '';
  isLoading = true;
  try {
    // Отправляем данные Telegram на бэкенд
    const response = await fetch('/api/v1/auth/telegram', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      credentials: 'include', // Нужно для получения Cookie
      body: JSON.stringify(tg)
    });

    // Если успешно — сохраняем сессию и идем на главную
    if (response.ok) {
      const data = await response.json();
      applySession(data.user, tg);
      await goto('/');
      return;
    }

    // Обработка ошибок по коду от сервера
    const code = await problemCode(response);
    if (code === 'telegram_not_linked') {
      errorMessage = 'Этот Telegram не привязан к аккаунту. Войдите по логину и паролю и привяжите Telegram в профиле.';
    } else if (code === 'telegram_auth_invalid') {
      errorMessage = 'Telegram не подтвердил вход. Попробуйте ещё раз.';
    } else if (response.status === 429) {
      errorMessage = 'Слишком много попыток. Подождите.';
    } else {
      errorMessage = 'Ошибка входа через Telegram';
    }
  } catch {
    // Сетевая ошибка (сервер недоступен)
    errorMessage = 'Сервер недоступен. Проверьте соединение.';
  } finally {
    isLoading = false; // Выключаем загрузку в любом случае
  }
}

  // --- Обычный вход по логину и паролю ---
  async function handleLogin(e: Event) {
    e.preventDefault(); // Отменяем стандартную отправку формы (перезагрузку)
    errorMessage = '';

    // Проверяем, что поля не пустые
    if (!login.trim() || !password.trim()) {
      errorMessage = 'Пожалуйста, заполните все поля';
      return;
    }

    isLoading = true;

    try {
      // Отправляем логин и пароль на сервер
      const response = await fetch('/api/v1/auth/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        credentials: 'include', // Важно для получения Cookie с сессией
        body: JSON.stringify({
          nickname: login,
          password: password,
          client: 'web' // Указываем, что мы веб-клиент
        })
      });

      // Если сервер вернул ошибку
      if (!response.ok) {
        if (response.status === 401) {
          errorMessage = 'Неверный логин или пароль';
        } else if (response.status === 429) {
          errorMessage = 'Слишком много попыток. Подождите.';
        } else {
          errorMessage = 'Ошибка авторизации';
        }
        return;
      }

      // Успешный вход: сохраняем сессию и идем на главную
      const data = await response.json();
      applySession(data.user);
      await goto('/');
    } catch (err) {
      errorMessage = 'Сервер недоступен. Проверьте соединение.';
    } finally {
      isLoading = false;
    }
  }
</script>

<!-- HTML-разметка страницы авторизации -->
<div class="login-page">
  <!-- Оранжевая шапка с логотипом -->
  <header class="login-header">
    <div class="logo-wrapper">
      <img src="/logo.png" alt="Himo" class="logo-img" />
    </div>
  </header>

  <!-- Основная часть с формой -->
  <main class="login-main">
    <h1 class="page-title">Авторизация</h1>

    <!-- Форма входа по логину и паролю -->
    <form class="login-form" onsubmit={handleLogin}>
      
      <!-- Поле логина -->
      <div class="input-group">
        <input type="text" bind:value={login} placeholder="Логин" disabled={isLoading} />
      </div>
      
      <!-- Поле пароля -->
      <div class="input-group">
        <input type="password" bind:value={password} placeholder="Пароль" disabled={isLoading} />
      </div>

      <!-- Блок с ошибкой (показывается, только если errorMessage не пустой) -->
      {#if errorMessage}
        <div class="error-message">{errorMessage}</div>
      {/if}

      <!-- Кнопка входа. Текст меняется, пока идет загрузка -->
      <button type="submit" class="submit-btn" disabled={isLoading}>
        {#if isLoading}Вход...{:else}Войти{/if}
      </button>
    </form>

    <!-- Блок входа через Telegram (показывается, если задан ID бота) -->
    {#if TELEGRAM_BOT_ID}
      <div class="tg-block">
        <div class="divider"><span>или</span></div>
        <button type="button" class="tg-btn" onclick={startTelegramLogin} disabled={isLoading}>
          <svg viewBox="0 0 24 24" width="22" height="22" aria-hidden="true"><path fill="currentColor" d="M9.78 18.65l.28-4.23 7.68-6.92c.34-.31-.07-.46-.52-.19L7.74 13.3 3.64 12c-.88-.25-.89-.86.2-1.3l15.97-6.16c.73-.33 1.43.18 1.15 1.3l-2.72 12.81c-.19.91-.74 1.13-1.5.71L12.6 16.3l-1.99 1.93c-.23.23-.42.42-.83.42z"/></svg>
          Войти через Telegram
        </button>
      </div>
    {/if}
  </main>
</div>

<style>
  /* --- Общий контейнер страницы --- */
  .login-page {
    display: flex;
    flex-direction: column;
    width: 100vw;
    height: 100vh;
    background-color: #0f0f0f;
    /* body в app.css с overflow: hidden — прокручиваем саму страницу, иначе на низких экранах форма обрезается */
    overflow-y: auto;
    box-sizing: border-box;
  }

  /* --- Оранжевая шапка --- */
  .login-header {
    background-color: #ff7a00;
    width: 100%;
    height: 40vh; /* Занимает 40% экрана */
    display: flex;
    justify-content: center;
    align-items: center;
    flex-shrink: 0;
  }

  .logo-wrapper {
    width: 220px;
    height: 220px;
  }

  .logo-img {
    width: 100%;
    height: 100%;
    object-fit: contain;
  }

  /* --- Основная часть --- */
  .login-main {
    flex: 1;
    display: flex;
    flex-direction: column;
    align-items: center;
    padding: 60px 16px 48px;
  }

  .page-title {
    color: #ffffff;
    font-size: 28px;
    font-weight: 700;
    margin: 0 0 40px 0;
  }

  .login-form {
    display: flex;
    flex-direction: column;
    width: 100%;
    max-width: 350px;
    gap: 20px;
  }

  /* --- Поля ввода --- */
  .input-group input {
    width: 100%;
    padding: 16px 24px;
    background-color: #1a1a1a;
    border: 1px solid #333;
    border-radius: 30px;
    color: #fff;
    font-size: 16px;
    outline: none;
    box-sizing: border-box;
    transition: border-color 0.2s;
  }

  .input-group input:focus {
    border-color: #ff7a00;
  }

  .input-group input::placeholder {
    color: #777;
  }

  .input-group input:disabled {
    background-color: #111;
    color: #555;
    cursor: not-allowed;
  }

  /* --- Кнопка входа --- */
  .submit-btn {
    width: 100%;
    padding: 16px;
    margin-top: 10px;
    background-color: #2a2a2a;
    color: #fff;
    border: none;
    border-radius: 30px;
    font-size: 16px;
    font-weight: 600;
    cursor: pointer;
    transition: all 0.2s;
  }

  .submit-btn:hover:not(:disabled) {
    background-color: #3a3a3a;
  }

  .submit-btn:disabled {
    background-color: #1a1a1a;
    color: #777;
    cursor: not-allowed;
  }

  /* --- Вывод ошибки --- */
  .error-message {
    background-color: rgba(255, 68, 68, 0.1);
    border: 1px solid #ff4444;
    color: #ff4444;
    padding: 12px;
    border-radius: 12px;
    font-size: 14px;
    text-align: center;
  }

  /* --- Telegram --- */
  .tg-block { width: 100%; max-width: 350px; }
  
  .tg-btn {
    width: 100%;
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 10px;
    padding: 14px;
    background: #54a9eb;
    color: #fff;
    border: none;
    border-radius: 30px;
    font-size: 16px;
    font-weight: 600;
    cursor: pointer;
    transition: background 0.2s;
  }

  .tg-btn:hover:not(:disabled) {
    background: #4a9bd9;
  }

  .tg-btn:disabled {
    background: #2a4a63;
    color: #999;
    cursor: not-allowed;
  }

  .divider {
    display: flex;
    align-items: center;
    gap: 12px;
    color: #777;
    font-size: 14px;
    margin: 24px 0 16px;
  }

  .divider::before,
  .divider::after {
    content: '';
    flex: 1;
    height: 1px;
    background: #333;
  }
</style>