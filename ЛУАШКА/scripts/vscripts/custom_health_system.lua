require("custom_health_api")

LinkLuaModifier("modifier_custom_health_user", "custom_health_system", LUA_MODIFIER_MOTION_NONE) -- ГЛАВНЫЙ МОДИФИКАТОР КАСТОМНОГО ХП, БЕЗ НЕГО ХП НЕ БУДЕТ. ВЫДАВАТЬ ТОМУ КОМУ ТОМУ
LinkLuaModifier("modifier_custom_strength_bonus", "custom_health_system", LUA_MODIFIER_MOTION_NONE) -- МОДИФИКАТОР КОТОРЫЙ НАЧИСЛЯЕТ ХП И РЕГЕН ЗА СИЛУ ПРЯМ КАК В ДОТЕ
LinkLuaModifier("modifier_custom_properties_updater", "custom_health_system", LUA_MODIFIER_MOTION_NONE) -- УУ СЛОЖНА, ОН КРЧ СОБИРАЕТ ВСЕ ЭФФЕКТЫ ОТ НАШИХ КАСТОМНЫХ МОДИФИКАТОРОВ.
-- ДА ДА ГЛОБАЛЬНЫЕ ТАБЛИЦЫ, ИМЕННО В НИХ ХРАНИТСЯ 64 БИТНОЕ ЧИСЛО ТОЕСТЬ НАШЕ БОЛЬШОЕ ЗДОРОВЬЕ.
_G.UNIT_HEALTH = _G.UNIT_HEALTH or {} -- Основное здоровье: {current = number, max = number}
_G.UNIT_HEALTH_DATA = _G.UNIT_HEALTH_DATA or {} -- Дополнительные данные: {base_health, base_regen, bonus_health_regen}
_G.CUSTOM_DAMAGE_IN_PROGRESS = _G.CUSTOM_DAMAGE_IN_PROGRESS or {} -- Флаг для избежания рекурсии

CustomHealthManager = CustomHealthManager or { timers = {} }

function UpdateUnitHealth(unit_index, current, max)
    if not IsServer() then return end
    _G.UNIT_HEALTH[unit_index] = { current = current, max = max }
end

function GetUnitHealthData(unit_index)
    return _G.UNIT_HEALTH_DATA[unit_index] or {}
end

local function PrepareNetTableData(value)
    if type(value) ~= "number" then value = tonumber(value) or 0 end
    return value > 2147483647 and tostring(value) or value
end

modifier_custom_strength_bonus = class({})

function modifier_custom_strength_bonus:IsHidden() return true end
function modifier_custom_strength_bonus:IsPurgable() return false end
function modifier_custom_strength_bonus:RemoveOnDeath() return false end

function modifier_custom_strength_bonus:DeclareFunctions()
    return {
        MODIFIER_PROPERTY_CUSTOM_MAX_HEALTH_BONUS,
        MODIFIER_PROPERTY_CUSTOM_FLAT_REGEN_BONUS
    }
end

function modifier_custom_strength_bonus:OnCreated()
    if IsServer() then
        self.multipliers = self:GetMultipliers()
        self.last_strength = self:GetParent():GetStrength()
    end
end

function modifier_custom_strength_bonus:GetMultipliers()
    return { health = 20, regen = 1 } -- ЗА 1 СИЛУ
end

function modifier_custom_strength_bonus:GetModifierCustomMaxHealthBonus()
    return self:GetParent():GetStrength() * self.multipliers.health
end

function modifier_custom_strength_bonus:GetModifierCustomFlatRegenBonus()
    return self:GetParent():GetStrength() * self.multipliers.regen
end

modifier_custom_health_user = class({})

function modifier_custom_health_user:IsHidden() return false end
function modifier_custom_health_user:IsPurgable() return false end
function modifier_custom_health_user:RemoveOnDeath() return false end

function modifier_custom_health_user:DeclareFunctions()
    return { MODIFIER_EVENT_ON_DEATH }
end

function modifier_custom_health_user:OnCreated(kv)
    if not IsServer() then return end
    
    local parent = self:GetParent()
    local unit_index = parent:GetEntityIndex()
    local initial_health = kv.health or 1
    
    UpdateUnitHealth(unit_index, initial_health, initial_health)
    
    _G.UNIT_HEALTH_DATA[unit_index] = {
        base_health = initial_health,
        base_regen = kv.health_regen or 0,
        bonus_health_regen = kv.health_regen or 0
    }
    
    parent:SetBaseMaxHealth(100)
    parent:SetMaxHealth(100)
    parent:SetHealth(100)
    
    parent:AddNewModifier(parent, nil, "modifier_custom_properties_updater", {})
    if parent:IsHero() then
        parent:AddNewModifier(parent, nil, "modifier_custom_strength_bonus", {})
    end

    self:StartIntervalThink(0.1)
end

function modifier_custom_health_user:OnDestroy()
    if not IsServer() then return end
    self:StartIntervalThink(-1)
    
    local parent = self:GetParent()
    if parent and not parent:IsNull() then
        local unit_index = parent:GetEntityIndex()
        CustomNetTables:SetTableValue("custom_health", tostring(unit_index), nil)
        
        if parent:HasModifier("modifier_custom_properties_updater") then
            parent:RemoveModifierByName("modifier_custom_properties_updater")
        end
    end
end

function modifier_custom_health_user:OnIntervalThink()
    if not IsServer() then return end
    
    local parent = self:GetParent()
    local unit_index = parent:GetEntityIndex()
    local health_info = _G.UNIT_HEALTH[unit_index]
    local health_data = _G.UNIT_HEALTH_DATA[unit_index]

    if health_info and health_data then
        local regen = self:GetParent():GetCustomHealthRegen() * 0.1 -- ПОМЕНЯЛ ИНТЕРВАЛ? ТУТ ТАК ЖЕ ПОМЕНЯЙ ДЛЯ ПРАВИЛНОГО РАСЧЕТА РЕГЕНЕРАЦИИ. СЕЙЧАС 1/10
        if regen > 0 then
            local new_current = math.min(health_info.max, health_info.current + regen)
            health_info.current = new_current
            UpdateUnitHealth(unit_index, new_current, health_info.max)
        end
    end
    
    self:UpdateNetworkTable()
end

function modifier_custom_health_user:UpdateNetworkTable()
    local parent = self:GetParent()
    local unit_index = parent:GetEntityIndex()
    local health_info = _G.UNIT_HEALTH[unit_index]
    local health_data = _G.UNIT_HEALTH_DATA[unit_index]
    
    if health_info and health_data then
        CustomNetTables:SetTableValue("custom_health", tostring(unit_index), {
            current_health = PrepareNetTableData(health_info.current),
            max_health = PrepareNetTableData(health_info.max),
            health_regen = PrepareNetTableData(self:GetParent():GetCustomHealthRegen())
        })
    end
end

function modifier_custom_health_user:OnDeath(params)
    if not IsServer() then return end
    
    local parent = self:GetParent()
    if parent == params.unit then
        self:RestoreHealthOnRespawn()
    end
end

function modifier_custom_health_user:RestoreHealthOnRespawn()
    local parent = self:GetParent()
    local unit_index = parent:GetEntityIndex()
    local health_info = _G.UNIT_HEALTH[unit_index]
    
    if health_info then
        health_info.current = health_info.max
        UpdateUnitHealth(unit_index, health_info.current, health_info.max)
        self:UpdateNetworkTable()
    end
end

gameMode2 = {}

-- ФИЛЬТР УРОНА
function ApplyCustomDamageFilter()
    if not IsServer() then return end
    
    local gameModeEntity = GameRules:GetGameModeEntity()
    if gameModeEntity then
        gameModeEntity:SetDamageFilter(Dynamic_Wrap(gameMode2, "CustomDamageFilter"), gameMode2)
    end
end

function gameMode2:CustomDamageFilter(filterTable)
    if not IsServer() then return true end
    
    local victim_index = filterTable["entindex_victim_const"]
    local damage = filterTable["damage"]
    local victim = EntIndexToHScript(victim_index)
    local attacker_index = filterTable["entindex_attacker_const"]
    local attacker = attacker_index and EntIndexToHScript(attacker_index)

    if not victim or victim:IsNull() then return true end

    -- Пропускаем урон если он уже обрабатывается нашим кастомным уроном
    if _G.CUSTOM_DAMAGE_IN_PROGRESS[victim_index] then
        return true
    end

    if victim:HasModifier("modifier_custom_health_user") then
        local unit_index = victim:GetEntityIndex()
        local health_info = _G.UNIT_HEALTH[unit_index]
        
        if health_info then
            -- ЕСЛИ ЕСТЬ МОДИФИКАТОР NO_DEATH - НЕ ДАЕМ УМЕРЕТЬ
            if victim:HasModifier("modifier_custom_no_death") and damage >= health_info.current then
                -- Оставляем 1 хп вместо смерти
                health_info.current = 1
                
                -- Блокируем урон в стандартной системе
                filterTable["damage"] = 0
                return false
            elseif damage >= health_info.current then
                -- ФАТАЛЬНЫЙ УРОН - обнуляем кастомное здоровье
                health_info.current = 0
                
                -- Устанавливаем флаг чтобы избежать рекурсии
                _G.CUSTOM_DAMAGE_IN_PROGRESS[victim_index] = true
                
                -- НАНОСИМ ФАТАЛЬНЫЙ УРОН РАВНЫЙ МАКСИМАЛЬНОМУ ЗДОРОВЬЮ ЖЕРТВЫ
                local damageTable = {
                    victim = victim,
                    attacker = attacker or victim,
                    damage = victim:GetMaxHealth(),
                    damage_type = DAMAGE_TYPE_PURE,
                    ability = nil,
                    damage_flags = DOTA_DAMAGE_FLAG_NO_SPELL_AMPLIFICATION + DOTA_DAMAGE_FLAG_NO_DAMAGE_MULTIPLIERS + DOTA_DAMAGE_FLAG_BYPASSES_INVULNERABILITY
                }
                ApplyDamage(damageTable)
                
                -- Снимаем флаг после нанесения урона
                _G.CUSTOM_DAMAGE_IN_PROGRESS[victim_index] = nil
                
                -- Блокируем оригинальный урон
                filterTable["damage"] = 0
                return false
            else
                -- ОБЫЧНЫЙ УРОН - вычитаем из кастомного здоровья
                health_info.current = health_info.current - damage
                
                -- Блокируем урон в стандартной системе
                filterTable["damage"] = 0
                return false
            end
        end
        filterTable["damage"] = 0
        return false
    end
    
    return true
end

-- ИНИЦИАЛИЗАЦИЯ ИГРЫ
function OnGameRulesStateChange()
    if GameRules:State_Get() == DOTA_GAMERULES_STATE_GAME_IN_PROGRESS then
        Timers:CreateTimer(10, function()
            ApplyCustomDamageFilter()
            
            -- Выдаем модификаторы героям
            for i = 0, DOTA_MAX_TEAM_PLAYERS-1 do
                if PlayerResource:IsValidPlayerID(i) then
                    local hero = PlayerResource:GetSelectedHeroEntity(i)
                    if hero then
                        hero:AddNewModifier(hero, nil, "modifier_custom_health_user", {
                            health = 10,
                            health_regen = 0
                        })
                    end
                end
            end
        end)
    end
end

ListenToGameEvent("game_rules_state_change", OnGameRulesStateChange, nil)