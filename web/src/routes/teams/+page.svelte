<!-- Экран команд -->

<script lang="ts">
  import { onMount } from 'svelte';
  import { goto } from '$app/navigation';

  // --- СОСТОЯНИЯ СТРАНИЦЫ ---
  let teams = $state<any[]>([]);       // Список команд, загруженных с сервера
  let isLoading = $state(true);        // Флаг загрузки (показываем пустой экран, пока грузим)
  let errorMessage = $state('');       // Текст ошибки, если что-то пошло не так

  // Состояния для экрана создания
  let isCreating = $state(false);      // Показывать ли форму создания
  let newTeamName = $state('');        // Название новой команды
  let isSubmitting = $state(false);    // Флаг отправки (блокирует кнопку "Создать")

  // Состояния для экрана настроек
  let editingTeamId = $state<string | null>(null); // ID команды, которую редактируем (null = экран списка)
  let editName = $state('');                       // Новое название команды
  let isEditingName = $state(false);               // Режим редактирования названия (вкл/выкл)
  let inviteInput = $state('');                    // Логин приглашаемого пользователя
  let invitedUsers = $state<string[]>([]);         // Список приглашенных (локально, для UI)

// --- ЗАГРУЗКА КОМАНД И УЧАСТНИКОВ ---
  // Делаем два этапа: 
  // 1. Получаем список команд.
  // 2. Для каждой команды отдельно запрашиваем её участников.
  async function loadTeams() {
    isLoading = true;
    try {
      // Этап 1: запрашиваем список команд у сервера
      const res = await fetch('/api/v1/teams', { credentials: 'include' });
      
      if (res.ok) {
        const data = await res.json();
        const fetchedTeams = data.items || [];
        
        // Этап 2: для каждой команды запрашиваем участников.
        // Используем временный массив teamsWithMembers, чтобы не менять основной teams до конца загрузки.
        const teamsWithMembers = [];
        
        for (const team of fetchedTeams) {
          let membersList = []; // По умолчанию список пустой
          
          try {
            // Отдельный запрос за участниками конкретной команды
            const membersRes = await fetch(`/api/v1/teams/${team.id}/members`, { credentials: 'include' });
            if (membersRes.ok) {
              const membersData = await membersRes.json();
              membersList = membersData.items || [];
            }
          } catch (e) {
            // Если участники одной команды не загрузились — не ломаем загрузку остальных,
            // просто пишем ошибку в консоль (список останется пустым).
            console.error(`Не удалось загрузить участников для ${team.name}`, e);
          }
          
          // Склеиваем данные команды с её участниками и добавляем в новый массив
          teamsWithMembers.push({ ...team, membersList });
        }

        // Заменяем старый список команд новым (с участниками). Svelte перерисует UI.
        teams = teamsWithMembers;
        
      } else if (res.status === 401) {
        // Если сессия истекла — перенаправляем на страницу входа
        goto('/login');
      } else {
        // Любая другая ошибка (500, 403 и т.д.)
        errorMessage = `Не удалось загрузить команды (Код: ${res.status})`;
      }
    } catch (e) {
      // Сетевая ошибка (сервер недоступен, нет интернета)
      console.error(e);
      errorMessage = 'Сервер недоступен';
    } finally {
      // Выключаем индикатор загрузки в любом случае (успех или ошибка)
      isLoading = false;
    }
  }

  // Запускаем загрузку при открытии страницы
  onMount(() => {
    loadTeams();
  });

  // --- СОЗДАНИЕ КОМАНДЫ ---
  async function createTeam() {
    // Проверка: не отправляем пустое название
    if (newTeamName.trim() === '') return;
    
    isSubmitting = true;
    errorMessage = '';

    try {
      // Отправляем POST-запрос на создание команды
      const res = await fetch('/api/v1/teams', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        credentials: 'include',
        body: JSON.stringify({ name: newTeamName })
      });

      if (res.ok) {
        // Команда создана — добавляем её в список (пока без участников)
        const newTeam = await res.json();
        teams.push({ ...newTeam, membersList: [] }); 
        
        // Сбрасываем форму и закрываем экран создания
        newTeamName = '';
        isCreating = false;
        
        // Перезагружаем список, чтобы подтянуть создателя как участника
        loadTeams();
      } else {
        // Ошибка от сервера — показываем код
        const errorData = await res.json().catch(() => ({}));
        errorMessage = `Ошибка ${res.status}: ${errorData.code || 'Неизвестная ошибка'}`;
      }
    } catch (e) {
      // Сетевая ошибка (сервер недоступен)
      errorMessage = 'Сервер недоступен';
    } finally {
      isSubmitting = false; // Выключаем кнопку "Создание..."
    }
  }

  // --- УДАЛЕНИЕ КОМАНДЫ ---
  async function deleteTeam(id: string) {
    if (!confirm('Вы уверены, что хотите удалить команду?')) return;
    errorMessage = '';

    try {
      const res = await fetch(`/api/v1/teams/${id}`, {
        method: 'DELETE',
        credentials: 'include'
      });
      //Если сервер сказал, что удаление прошло успешно (код 200 или 204), 
      // то убираем эту команду из списка на экране, чтобы она не висела там до перезагрузки страницы.
      if (res.ok || res.status === 204) {
        // Убираем команду из локального списка
        teams = teams.filter((t: any) => t.id !== id);
      } else {
        errorMessage = 'Не удалось удалить команду';
      }
    } catch (e) {
      errorMessage = 'Ошибка сервера';
    }
  }

  // --- ОТКРЫТИЕ НАСТРОЕК ---
  // Заполняем поля для редактирования данными выбранной команды
  function openSettings(id: string) {
    const team = teams.find((t: any) => t.id === id);
    if (!team) return;
    
    editingTeamId = id;
    editName = team.name;
    inviteInput = '';
    invitedUsers = []; 
    isEditingName = false;
  }

  function toggleNameEdit() {
    isEditingName = !isEditingName;
  }

  // --- СОХРАНЕНИЕ НАСТРОЕК ---
  // Отправляем PATCH-запрос с новым названием команды
  async function saveSettings() {
    if (!editingTeamId) return;
    
    try {
      const res = await fetch(`/api/v1/teams/${editingTeamId}`, {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json' },
        credentials: 'include',
        body: JSON.stringify({ name: editName })
      });

      if (res.ok) {
        const updatedTeam = await res.json();
        // Обновляем название в локальном списке
        const index = teams.findIndex((t: any) => t.id === editingTeamId);
        if (index !== -1) teams[index].name = updatedTeam.name;
        
        editingTeamId = null; // Возвращаемся к списку
      } else {
        errorMessage = 'Не удалось сохранить настройки';
      }
    } catch (e) {
      errorMessage = 'Ошибка сервера при сохранении';
    }
  }

  // --- ПРИГЛАШЕНИЕ УЧАСТНИКОВ (ПОКА ЛОКАЛЬНО) ---
  // В реальности здесь должен быть запрос к API /invitations
  function inviteUser() {
    if (inviteInput.trim() !== '' && !invitedUsers.includes(inviteInput)) {
      invitedUsers.push(inviteInput);
      inviteInput = '';
    }
  }

  function removeInvited(user: string) {
    invitedUsers = invitedUsers.filter(u => u !== user);
  }
</script>

<div class="teams-page">
  
  {#if isLoading}
    <!-- Пока грузим — пустой экран, чтобы не было мигания текста -->
    <div style="height: 50vh;"></div>
  {:else}
    
    <!-- Вывод ошибки, если есть -->
    {#if errorMessage}
      <div class="error-message" style="color: #ff4444; margin-bottom: 20px;">{errorMessage}</div>
    {/if}

    <!-- ==================== ЭКРАН СОЗДАНИЯ ==================== -->
    {#if isCreating}
      <div class="form-container">
        <h2 class="page-title">Создание новой команды</h2>
        <input 
          type="text" 
          bind:value={newTeamName} 
          placeholder="Название команды" 
          class="text-input"
          disabled={isSubmitting}
        />
        <div class="form-actions">
          <button class="btn primary" onclick={createTeam} disabled={isSubmitting}>
            {isSubmitting ? 'Создание...' : 'Создать'}
          </button>
          <button class="btn secondary" onclick={() => isCreating = false}>Назад</button>
        </div>
      </div>

    <!-- ==================== ЭКРАН НАСТРОЕК ==================== -->
    {:else if editingTeamId !== null}
      <div class="form-container">
        <h2 class="page-title">Команда “{editName}”</h2>
        
        <!-- Поле изменения названия -->
        <div class="input-wrapper">
          <input 
            type="text" 
            bind:value={editName} 
            class="text-input"
            class:editing={isEditingName}
            disabled={!isEditingName}
            placeholder="Название команды"
          />
          <button class="input-icon-btn" onclick={toggleNameEdit} aria-label="Редактировать">
            {#if isEditingName}
              <!-- Галочка (сохранить) -->
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"></polyline></svg>
            {:else}
              <!-- Карандаш (редактировать) -->
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 20h9"></path><path d="M16.5 3.5a2.121 2.121 0 0 1 3 3L7 19l-4 1 1-4L16.5 3.5z"></path></svg>
            {/if}
          </button>
        </div>

        <!-- Поле приглашения участника -->
        <div class="input-wrapper">
          <input 
            type="text" 
            bind:value={inviteInput} 
            placeholder="Добавьте пользователя в команду по его логину" 
            class="text-input"
            onkeydown={(e) => e.key === 'Enter' && inviteInput.trim() !== '' && inviteUser()}
          />
          <button 
            class="input-icon-btn" 
            onclick={inviteUser} 
            disabled={inviteInput.trim() === ''}
            aria-label="Найти"
          >
            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="11" cy="11" r="8"></circle><line x1="21" y1="21" x2="16.65" y2="16.65"></line></svg>
          </button>
        </div>

        <!-- Список приглашенных (локальный) -->
        {#if invitedUsers.length > 0}
          <div class="participants-container">
            {#each invitedUsers as user, index}
              <div class="participant-row">
                <span class="participant-name">{user}</span>
                <span class="participant-status">Приглашение отправлено</span>
                <button class="remove-btn" onclick={() => removeInvited(user)} aria-label="Удалить из команды">
                  <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
                    <polyline points="3 6 5 6 21 6"></polyline>
                    <path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"></path>
                  </svg>
                </button>
              </div>
              {#if index < invitedUsers.length - 1}
                <div class="divider"></div>
              {/if}
            {/each}
          </div>
        {/if}

        <div class="form-actions">
          <button class="btn primary" onclick={saveSettings}>Сохранить</button>
          <button class="btn secondary" onclick={() => editingTeamId = null}>Назад</button>
        </div>
      </div>

    <!-- ==================== СПИСОК КОМАНД ==================== -->
    {:else}
      <div class="teams-list">
        {#each teams as team (team.id)}
          <div class="team-card">
            <div class="team-info">
              <div class="team-header">
                <h3 class="team-title">{team.name}</h3>
                
                <!-- Кнопки управления (только для не-личных команд) -->
                {#if !team.is_personal}
                  <div class="team-controls">
                    <button class="icon-btn" onclick={() => openSettings(team.id)} aria-label="Настройки">
                      <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="3"></circle><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1 0 2.83 2 2 0 0 1-2.83 0l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-2 2 2 2 0 0 1-2-2v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83 0 2 2 0 0 1 0-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1-2-2 2 2 0 0 1 2-2h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 0-2.83 2 2 0 0 1 2.83 0l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 2-2 2 2 0 0 1 2 2v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 0 2 2 0 0 1 0 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 2 2 2 2 0 0 1-2 2h-.09a1.65 1.65 0 0 0-1.51 1z"></path></svg>
                    </button>
                    <button class="icon-btn delete" onclick={() => deleteTeam(team.id)} aria-label="Удалить команду">
                      <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="3 6 5 6 21 6"></polyline><path d="M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"></path></svg>
                    </button>
                  </div>
                {/if}
              </div>
              
              <!-- Список участников команды -->
              <div class="team-members-list">
                <span class="team-participants-label">Участники: </span>
                {#if team.membersList && team.membersList.length > 0}
                  {#each team.membersList as member, index}
                    <span class="member-name" class:owner={member.role === 'owner'}>
                      {member.user.nickname}
                    </span>{#if index < team.membersList.length - 1}, {/if}
                  {/each}
                {:else}
                  <span class="team-participants">Нет данных</span>
                {/if}
              </div>
            </div>
            
            <!-- Ссылка на кабели этой команды -->
            <a href="/teams/cables?id={team.id}" class="cables-link">Перейти в раздел кабелей</a>
          </div>
        {/each}
      </div>

      <button class="create-team-btn" onclick={() => isCreating = true}>
        Создать команду
      </button>
    {/if}
  {/if}

</div>

<style>
  /* --- Общий контейнер страницы --- */
  .teams-page { display: flex; flex-direction: column; align-items: center; justify-content: center; width: 100%; height: 100%; }

  /* --- Экран создания и настроек --- */
  .form-container { display: flex; flex-direction: column; align-items: center; width: 100%; max-width: 600px; gap: 20px; }
  .page-title { color: #ffffff; font-size: 24px; font-weight: 700; margin: 0 0 20px 0; text-align: center; }
  .input-wrapper { position: relative; width: 100%; }
  .text-input { width: 100%; padding: 18px 55px 18px 24px; background-color: #1a1a1a; border: 1px solid #333; border-radius: 30px; color: #fff; font-size: 16px; outline: none; box-sizing: border-box; transition: all 0.2s; }
  .text-input:disabled { background-color: #111; color: #888; border-color: #222; cursor: not-allowed; }
  .text-input.editing { background-color: #1a1a1a; color: #fff; border-color: #ff7a00; box-shadow: 0 0 0 2px rgba(255, 122, 0, 0.2); cursor: text; }
  .text-input::placeholder { color: #666; }
  .input-icon-btn { position: absolute; right: 20px; top: 50%; transform: translateY(-50%); background: none; border: none; color: #777; cursor: pointer; padding: 5px; display: flex; align-items: center; transition: all 0.2s; }
  .input-icon-btn:disabled { color: #333; cursor: default; }
  .input-icon-btn:not(:disabled):hover { color: #ff7a00; }

  /* --- Список приглашенных --- */
  .participants-container { width: 100%; background-color: #1a1a1a; border: 1px solid #333; border-radius: 20px; display: flex; flex-direction: column; overflow: hidden; margin-top: 10px; }
  .participant-row { display: flex; align-items: center; padding: 16px 24px; transition: background-color 0.2s; }
  .participant-row:hover { background-color: #222; }
  .participant-name { font-weight: 600; color: #fff; font-size: 15px; }
  .participant-status { font-size: 13px; color: #777; margin-left: auto; margin-right: 20px; }
  .remove-btn { background: none; border: none; color: #666; cursor: pointer; display: flex; align-items: center; padding: 4px; transition: color 0.2s; }
  .remove-btn:hover { color: #ff4444; }
  .divider { height: 1px; background-color: #333; margin: 0 24px; }

  /* --- Кнопки --- */
  .form-actions { display: flex; gap: 20px; width: 100%; justify-content: center; margin-top: 20px; }
  .btn { padding: 16px 40px; border-radius: 30px; font-size: 16px; font-weight: 600; cursor: pointer; transition: all 0.2s; border: 1px solid transparent; }
  .btn.primary { background-color: #ff7a00; color: #000; }
  .btn.primary:hover { background-color: #ff9933; }
  .btn.secondary { background-color: #1a1a1a; color: #fff; border-color: #333; }
  .btn.secondary:hover { border-color: #ff7a00; color: #ff7a00; }

  /* --- Список команд --- */
  .teams-list { display: flex; flex-direction: column; gap: 16px; width: 100%; max-width: 700px; }
  .team-card { width: 100%; background-color: #1a1a1a; border: 1px solid #333; border-radius: 16px; padding: 24px 30px; display: flex; justify-content: space-between; align-items: center; box-shadow: 0 4px 20px rgba(0, 0, 0, 0.4); box-sizing: border-box; }
  .team-info { display: flex; flex-direction: column; gap: 6px; }
  .team-header { display: flex; align-items: center; gap: 12px; }
  .team-title { margin: 0; font-size: 18px; font-weight: 700; color: #ffffff; }

  .cables-link { color: #ff7a00; font-size: 14px; text-decoration: none; font-weight: 500; transition: text-shadow 0.2s ease; white-space: nowrap; }
  .cables-link:hover { text-shadow: 0 0 8px rgba(255, 122, 0, 0.6); text-decoration: underline; text-underline-offset: 4px; }

  .create-team-btn { background-color: #1a1a1a; color: #ffffff; border: 1px solid #333; padding: 14px 40px; border-radius: 25px; font-size: 16px; font-weight: 500; cursor: pointer; transition: all 0.2s ease; margin-top: 20px; }
  .create-team-btn:hover { border-color: #ff7a00; color: #ff7a00; box-shadow: 0 0 15px rgba(255, 122, 0, 0.15); }

  .team-controls { display: flex; gap: 8px; margin-left: 10px; }
  .icon-btn { background: none; border: none; color: #666; cursor: pointer; padding: 4px; display: flex; align-items: center; justify-content: center; transition: color 0.2s; }
  .icon-btn:hover { color: #ff7a00; }
  .icon-btn.delete:hover { color: #ff4444; }

  /* --- Список участников --- */
  .team-members-list { font-size: 13px; color: #888; margin-top: 4px; line-height: 1.4; }
  .team-participants-label { color: #666; }
  .member-name { color: #ccc; }
  .member-name.owner { color: #ff7a00; font-weight: 600; }
</style>