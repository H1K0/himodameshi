<!-- 
  Корневой макет приложения.
  Отвечает за общий каркас: оранжевый сайдбар с меню и кнопкой выхода.
  Скрывает сайдбар на странице логина (/login) и выводит только контент.
-->
<script lang="ts">
  import { page } from '$app/state';
  import { goto } from '$app/navigation';
  import { userProfile } from '#lib/store.svelte';
  import '../app.css'; 
  
  let { children } = $props(); // Сюда SvelteKit передает содержимое конкретной страницы

  // --- Выход из системы ---
  // Отправляем запрос на сервер, чтобы удалить Cookie-сессию,
  // затем сбрасываем локальное состояние и идем на логин.
  async function handleLogout() {
    try {
      await fetch('/api/v1/auth/logout', {
        method: 'POST',
        credentials: 'include'
      });
    } catch (e) {
      console.error('Не удалось выйти на сервере', e);
    }

    userProfile.isAuthenticated = false;
    userProfile.username = '';
    goto('/login');
  }
</script>

<!-- 
  Проверяем текущий маршрут: 
  если это НЕ страница логина, показываем сайдбар и контент.
  Если это логин — только контент (без меню).
-->
{#if page.url.pathname !== '/login'}
  <div class="app-container">
    <!-- Сайдбар (виден только авторизованным) -->
    <aside class="sidebar">
      <div class="logo-wrapper">
        <img src="/logo.png" alt="Himo Logo" class="logo-img" />
      </div>
      
      <nav class="nav-menu">
        <a href="/" class="nav-item" class:active={page.url.pathname === '/'}>
          Моя страница
        </a>
        <a href="/teams" class="nav-item" class:active={page.url.pathname === '/teams'}>
          Команды
        </a>
      </nav>

      <button class="logout-btn" onclick={handleLogout}>Выход</button>
    </aside>

    <!-- Основной контент: здесь рендерится текущая страница -->
    <main class="main-content">
      {@render children()}
    </main>
  </div>
{:else}
  <!-- Страница логина: сайдбар скрыт, контент на весь экран -->
  <main class="login-layout">
    {@render children()}
  </main>
{/if}

<style>
  /* --- Общий каркас приложения --- */
  .app-container {
    display: flex;
    width: 100vw;
    height: 100vh;
    background-color: #0f0f0f;
    margin: 0;
    padding: 0;
    overflow: hidden;
  }

  /* --- Оранжевый сайдбар --- */
  .sidebar {
    width: 280px;
    background-color: #ff7a00;
    display: flex;
    flex-direction: column;
    align-items: center;
    padding: 40px 20px;
    box-sizing: border-box;
    flex-shrink: 0;
  }

  .logo-wrapper {
    margin-bottom: 40px;
    display: flex;
    justify-content: center;
    width: 100%;
  }

  .logo-img {
    width: 160px;
    height: 160px;
    object-fit: contain;
  }

  /* --- Навигация --- */
  .nav-menu {
    display: flex;
    flex-direction: column;
    gap: 15px;
    width: 100%;
  }

  .nav-item {
    display: block;
    width: 100%;
    padding: 12px 20px;
    background-color: transparent;
    color: #fff;
    text-decoration: none;
    border-radius: 25px;
    text-align: center;
    font-weight: 600;
    box-sizing: border-box;
    border: 2px solid #ffb366;
    transition: all 0.2s ease;
  }

  .nav-item:hover {
    background-color: rgba(255, 255, 255, 0.1);
    border-color: #fff;
  }

  .nav-item.active {
    background-color: #ffb366;
    color: #0f0f0f;
    border-color: #ffb366;
    box-shadow: 0 4px 10px rgba(0,0,0,0.15);
  }

  /* --- Кнопка выхода --- */
  .logout-btn {
    margin-top: auto;
    width: 100%;
    padding: 12px 20px;
    background-color: transparent;
    color: #fff;
    border: 2px solid #ffb366;
    border-radius: 25px;
    font-size: 16px;
    font-weight: 600;
    cursor: pointer;
    transition: all 0.2s ease;
  }

  .logout-btn:hover {
    background-color: rgba(255, 255, 255, 0.1);
    border-color: #fff;
  }

  /* --- Основной контент --- */
  .main-content {
    flex: 1;
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    padding: 60px 40px;
    box-sizing: border-box;
    background-color: #0f0f0f;
    overflow-y: auto;
  }

  /* --- Страница логина (без сайдбара) --- */
  .login-layout {
    width: 100vw;
    height: 100vh;
    background-color: #0f0f0f;
  }
</style>