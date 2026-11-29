<script lang="ts">
  import { onMount } from 'svelte';
  import { goto } from '$app/navigation';
  import { userProfile } from '#lib/store.svelte'; // Импортируем хранилище

  // Числовой id бота Telegram Login Widget — часть токена до двоеточия. У бота в @BotFather
  // через /setdomain должен быть домен, с которого открыта страница, а токен этого бота —
  // в TELEGRAM_BOT_TOKEN у Hub.
  const TELEGRAM_BOT_ID = import.meta.env.VITE_TELEGRAM_BOT_ID ?? '';

  type TelegramUser = {
    id: number;
    first_name: string;
    last_name?: string;
    username?: string;
    photo_url?: string;
    auth_date: number;
    hash: string;
  };

  // Состояния для полей ввода
  let login = $state('');
  let password = $state('');

  // Состояния для UI
  let isLoading = $state(false);
  let errorMessage = $state('');

  // Вход редиректом, а не через iframe виджета: iframe oauth.telegram.org на чужой странице —
  // сторонний контекст, браузер режет ему cookie, и после попапа он не может забрать результат.
  // При редиректе Telegram открыт как основной сайт и возвращает данные в #tgAuthResult=<base64>.
  function startTelegramLogin() {
    const params = new URLSearchParams({
      bot_id: TELEGRAM_BOT_ID,
      origin: location.origin,
      request_access: 'write',
      return_to: location.origin + location.pathname
    });
    location.href = 'https://oauth.telegram.org/auth?' + params;
  }

  function takeTelegramResult(): TelegramUser | null {
    const match = location.hash.match(/[#?&]tgAuthResult=([A-Za-z0-9\-_=]*)$/);
    if (!match) return null;
    history.replaceState(null, '', location.pathname + location.search);
    try {
      const b64 = match[1].replace(/-/g, '+').replace(/_/g, '/');
      const bytes = Uint8Array.from(atob(b64.padEnd(Math.ceil(b64.length / 4) * 4, '=')), (c) => c.charCodeAt(0));
      const data = JSON.parse(new TextDecoder().decode(bytes));
      return data && data.id && data.hash ? data : null;
    } catch {
      return null;
    }
  }

  onMount(() => {
    const tg = takeTelegramResult();
    if (tg) handleTelegram(tg);
  });

  async function problemCode(response: Response): Promise<string> {
    try {
      return (await response.json()).code ?? '';
    } catch {
      return '';
    }
  }

  function applySession(user: any, tg?: TelegramUser | null) {
    userProfile.username = user.nickname;
    userProfile.firstName = tg?.first_name ?? '';
    userProfile.lastName = tg?.last_name ?? '';
    userProfile.isTelegramLinked = Boolean(user.telegram) || Boolean(tg);
    userProfile.isAuthenticated = true;
  }

  async function handleTelegram(tg: TelegramUser) {
    errorMessage = '';
    isLoading = true;
    try {
      const response = await fetch('/api/v1/auth/telegram', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        credentials: 'include',
        body: JSON.stringify(tg)
      });

      if (response.ok) {
        const data = await response.json();
        applySession(data.user, tg);
        await goto('/');
        return;
      }

      const code = await problemCode(response);
      if (code === 'telegram_not_linked') {
        // Регистрации через Telegram нет (ADR-016): сначала вход по паролю и привязка в профиле
        errorMessage = 'Этот Telegram не привязан к аккаунту. Войдите по логину и паролю и привяжите Telegram в профиле.';
      } else if (code === 'telegram_auth_invalid') {
        errorMessage = 'Telegram не подтвердил вход. Попробуйте ещё раз.';
      } else if (response.status === 429) {
        errorMessage = 'Слишком много попыток. Подождите.';
      } else {
        errorMessage = 'Ошибка входа через Telegram';
      }
    } catch {
      errorMessage = 'Сервер недоступен. Проверьте соединение.';
    } finally {
      isLoading = false;
    }
  }

    async function handleLogin(e: Event) {
    e.preventDefault();
    errorMessage = '';

    if (!login.trim() || !password.trim()) {
      errorMessage = 'Пожалуйста, заполните все поля';
      return;
    }

    isLoading = true;

    try {
      const response = await fetch('/api/v1/auth/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        credentials: 'include', // Важно для получения Cookie
        body: JSON.stringify({
          nickname: login,
          password: password,
          client: 'web' // Указываем, что мы веб-клиент
        })
      });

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

      const data = await response.json();

      // Сохраняем данные пользователя из ответа сервера
      applySession(data.user);

      await goto('/');
    } catch (err) {
      errorMessage = 'Сервер недоступен. Проверьте соединение.';
    } finally {
      isLoading = false;
    }
  }
</script>

<div class="login-page">
  <!-- Шапка с логотипом -->
  <header class="login-header">
    <div class="logo-wrapper">
      <img src="/logo.png" alt="Himo" class="logo-img" />
    </div>
  </header>

  <!-- Форма авторизации -->
  <main class="login-main">
    <h1 class="page-title">Авторизация</h1>

    <form class="login-form" onsubmit={handleLogin}>

      <!-- Поле логина -->
      <div class="input-group">
        <input
          type="text"
          bind:value={login}
          placeholder="Логин"
          disabled={isLoading}
        />
      </div>

      <!-- Поле пароля -->
      <div class="input-group">
        <input
          type="password"
          bind:value={password}
          placeholder="Пароль"
          disabled={isLoading}
        />
      </div>

      <!-- Вывод ошибки -->
      {#if errorMessage}
        <div class="error-message">
          {errorMessage}
        </div>
      {/if}

      <!-- Кнопка входа -->
      <button type="submit" class="submit-btn" disabled={isLoading}>
        {#if isLoading}
          Вход...
        {:else}
          Войти
        {/if}
      </button>

    </form>

    <!-- Вход через Telegram — только для уже привязанных аккаунтов -->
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

  /* Кнопка */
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

  /* Ошибка */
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
  .tg-btn { width: 100%; display: flex; align-items: center; justify-content: center; gap: 10px; padding: 14px; background: #54a9eb; color: #fff; border: none; border-radius: 30px; font-size: 16px; font-weight: 600; cursor: pointer; transition: background 0.2s; }
  .tg-btn:hover:not(:disabled) { background: #4a9bd9; }
  .tg-btn:disabled { background: #2a4a63; color: #999; cursor: not-allowed; }
  .divider { display: flex; align-items: center; gap: 12px; color: #777; font-size: 14px; margin: 24px 0 16px; }
  .divider::before, .divider::after { content: ''; flex: 1; height: 1px; background: #333; }
</style>
