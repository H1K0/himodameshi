<!-- Профиль пользователя: загрузка данных, смена логина через API, кнопка Telegram. -->

<script lang="ts">
  import { onMount } from 'svelte';
  import { goto } from '$app/navigation';
  import { userProfile } from '#lib/store.svelte';

  // --- Состояния ---
  let isLoading = $state(true);          // Показывает пустой экран, пока грузится профиль
  let isEditingUsername = $state(false); // Режим редактирования логина (вкл/выкл)

  // --- Загрузка профиля при открытии страницы ---
  // Делаем запрос к API, чтобы получить актуальный логин и статус Telegram
  onMount(async () => {
    try {
      const res = await fetch('/api/v1/me', { credentials: 'include' });
      
      if (res.ok) {
        const data = await res.json();
        userProfile.username = data.nickname; // Сохраняем логин в хранилище
        userProfile.isTelegramLinked = !!data.telegram; // Привязан ли Telegram
      } else if (res.status === 401) {
        // Сессия истекла — выкидываем на логин
        userProfile.isAuthenticated = false;
        goto('/login');
      }
    } catch (e) {
      console.error('Ошибка загрузки профиля', e);
    } finally {
      isLoading = false; // Выключаем загрузку (в любом случае)
    }
  });

  // --- Сохранение нового логина на сервере ---
  // Если мы в режиме редактирования — отправляем PATCH запрос.
  // Если нет — просто включаем режим редактирования.
  async function toggleUsernameEdit() {
    if (isEditingUsername) {
      if (userProfile.username.trim() === '') {
        alert('Логин не может быть пустым');
        return;
      }

      try {
        const res = await fetch('/api/v1/me', {
          method: 'PATCH',
          headers: { 'Content-Type': 'application/json' },
          credentials: 'include',
          body: JSON.stringify({ nickname: userProfile.username })
        });

        if (res.ok) {
          const data = await res.json();
          userProfile.username = data.nickname;
          isEditingUsername = false; // Выходим из режима редактирования
        } else if (res.status === 409) {
          alert('Этот логин уже занят');
        } else {
          alert('Ошибка при сохранении логина');
        }
      } catch (e) {
        console.error(e);
        alert('Сервер недоступен');
      }
    } else {
      isEditingUsername = true; // Включаем режим редактирования
    }
  }

  // --- Заглушка для Telegram ---
  // В реальности здесь должен быть вызов Telegram Login Widget
  function toggleTelegram() {
    userProfile.isTelegramLinked = !userProfile.isTelegramLinked;
  }
</script>

<div class="profile-page">
  {#if isLoading}
    <!-- Пока грузится профиль — показываем пустое место (без мигания "Загрузка...") -->
    <div style="height: 50vh;"></div>
  {:else}
    <!-- --- Форма профиля (только логин) --- -->
    <form class="profile-form" onsubmit={(e) => e.preventDefault()}>
      <div class="input-group">
        <input 
          type="text" 
          bind:value={userProfile.username} 
          placeholder="Логин" 
          disabled={!isEditingUsername} 
          class:editing={isEditingUsername}
        />
        <!-- Кнопка-карандаш / галочка -->
        <button type="button" class="icon-btn" onclick={toggleUsernameEdit}>
          {#if isEditingUsername}
            <!-- Галочка (сохранить) -->
            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="20 6 9 17 4 12"></polyline></svg>
          {:else}
            <!-- Карандаш (редактировать) -->
            <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 20h9"></path><path d="M16.5 3.5a2.121 2.121 0 0 1 3 3L7 19l-4 1 1-4L16.5 3.5z"></path></svg>
          {/if}
        </button>
      </div>
    </form>

    <!-- --- Кнопка привязки Telegram --- -->
    <button class="telegram-btn" onclick={toggleTelegram}>
      {#if userProfile.isTelegramLinked}
        - отвязать ТГ
      {:else}
        + привязать ТГ
      {/if}
    </button>
  {/if}
</div>

<style>
  /* --- Общий контейнер профиля --- */
  .profile-page { 
    display: flex; 
    flex-direction: column; 
    align-items: center; 
    width: 100%; 
    max-width: 400px; 
    margin-top: 40px; 
  }
  
  /* --- Форма --- */
  .profile-form { 
    display: flex; 
    flex-direction: column; 
    gap: 16px; 
    width: 100%; 
    margin-bottom: 30px; 
  }
  
  .input-group { 
    position: relative; 
    display: flex; 
    align-items: center; 
    width: 100%; 
  }
  
  .input-group input { 
    width: 100%; 
    padding: 14px 45px 14px 20px; 
    background-color: #1a1a1a; 
    border: 1px solid #333; 
    border-radius: 25px; 
    font-size: 16px; 
    color: #fff; 
    outline: none; 
    transition: all 0.2s ease; 
  }
  
  /* Поле в режиме "только чтение" */
  .input-group input:disabled { 
    background-color: #121212; 
    color: #aaa; 
    border-color: #222; 
    cursor: not-allowed; 
    opacity: 0.8; 
  }
  
  /* Поле в режиме редактирования (подсвечено оранжевым) */
  .input-group input.editing { 
    background-color: #1a1a1a; 
    color: #fff; 
    border-color: #ff7a00; 
    box-shadow: 0 0 0 2px rgba(255, 122, 0, 0.2); 
    cursor: text; 
  }
  
  /* Кнопка с иконкой (карандаш/галочка) */
  .icon-btn { 
    position: absolute; 
    right: 15px; 
    background: none; 
    border: none; 
    cursor: pointer; 
    color: #777; 
    display: flex; 
    align-items: center; 
    justify-content: center; 
    padding: 5px; 
    transition: color 0.2s; 
  }
  
  .icon-btn:hover { 
    color: #ff7a00; 
  }
  
  /* --- Кнопка Telegram --- */
  .telegram-btn { 
    background: none; 
    border: none; 
    color: #ff7a00; 
    font-size: 16px; 
    font-weight: bold; 
    cursor: pointer; 
    padding: 10px; 
    transition: all 0.2s; 
  }
  
  .telegram-btn:hover { 
    text-shadow: 0 0 10px rgba(255, 122, 0, 0.5); 
    transform: translateY(-1px); 
  }
</style>