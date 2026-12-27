#!/usr/bin/env bash
set -e

mkdir -p src/main/java/com/example/hachi/mixin
mkdir -p src/main/java/com/example/hachi/net
mkdir -p src/main/java/com/example/hachi/client
mkdir -p src/main/resources/assets/hachi/lang

cat > build.gradle <<'EOF'
plugins {
    id 'fabric-loom' version '1.6-SNAPSHOT'
    id 'maven-publish'
}

version = project.mod_version
group = project.maven_group

base {
    archivesName = project.archives_base_name
}

repositories {
}

dependencies {
    minecraft "com.mojang:minecraft:${project.minecraft_version}"
    mappings "net.fabricmc:yarn:${project.yarn_mappings}:v2"
    modImplementation "net.fabricmc:fabric-loader:${project.loader_version}"
    modImplementation "net.fabricmc.fabric-api:fabric-api:${project.fabric_version}"
}

processResources {
    inputs.property "version", project.version
    filesMatching("fabric.mod.json") {
        expand "version": project.version
    }
}

tasks.withType(JavaCompile).configureEach {
    it.options.release = 17
}

java {
    withSourcesJar()
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

jar {
    from("LICENSE") {
        rename { "${it}_${project.base.archivesName.get()}" }
    }
}
EOF

cat > settings.gradle <<'EOF'
pluginManagement {
    repositories {
        maven {
            name = 'Fabric'
            url = 'https://maven.fabricmc.net/'
        }
        mavenCentral()
        gradlePluginPortal()
    }
}
EOF

cat > gradle.properties <<'EOF'
# Gradle
org.gradle.jvmargs=-Xmx2G
org.gradle.parallel=true

# Fabric / Minecraft
minecraft_version=1.20.1
yarn_mappings=1.20.1+build.10
loader_version=0.15.11
fabric_version=0.92.2+1.20.1

# Mod
mod_version=1.0.0
maven_group=com.example
archives_base_name=hachi
EOF

cat > .gitignore <<'EOF'
# Gradle
.gradle/
build/
out/
classes/

# Fabric
run/
remappedSrc/

# IDE
.idea/
*.iml
*.ipr
*.iws
.vscode/
.settings/
.classpath
.project
bin/

# OS
.DS_Store
Thumbs.db
EOF

cat > LICENSE <<'EOF'
MIT License

Copyright (c) 2024 Hachi Mod

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
EOF

cat > README.md <<'EOF'
# 『捌』斩击模组 (Hachi)

Fabric 1.20.1 斩击模组。

## 功能

- 按 R 键（可在游戏内改键）释放斩击『捌』
- 斩击范围为玩家前方 10 格 × 宽 5 格 × 高 3 格
- 范围内所有生物受到当前生命值 5% 的伤害（固定值，无视护甲、无法被盾牌格挡）
- 无冷却，可连续快速释放
- 不破坏方块，也不做视线检测，隔墙同样能锁定并斩中
- 每 tick 自动斩落朝玩家飞来的远程攻击（箭、火球、三叉戟等），斩击后投射物消失
- 被斩的目标身上会出现 1~2 条随机方向的发光线条：
  - 红色线：外层红色发光，内层纯黑
  - 白色线：纯白发光
- 线条为扁平柳叶形（中间宽、两端尖），长度按生物体型等比缩放
- 纯客户端渲染，没有粒子，只有线；伤害结算后 2 tick 立即消失

## 构建

    gradle wrapper
    ./gradlew build

构建产物在 build/libs/hachi-1.0.0.jar。

## 运行

    ./gradlew runClient
EOF

cat > src/main/resources/fabric.mod.json <<'EOF'
{
  "schemaVersion": 1,
  "id": "hachi",
  "version": "${version}",
  "name": "Hachi - 『捌』",
  "description": "按 R 键释放『捌』：斩击前方 10x5 范围，造成当前生命值 5% 伤害，并自动斩落袭来的远程攻击。",
  "authors": [],
  "license": "MIT",
  "environment": "*",
  "entrypoints": {
    "main": ["com.example.hachi.HachiMod"],
    "client": ["com.example.hachi.client.HachiClient"]
  },
  "mixins": ["hachi.mixins.json"],
  "depends": {
    "fabricloader": ">=0.15.0",
    "fabric-api": "*",
    "minecraft": "~1.20.1",
    "java": ">=17"
  }
}
EOF

cat > src/main/resources/hachi.mixins.json <<'EOF'
{
  "required": true,
  "minVersion": "0.8",
  "package": "com.example.hachi.mixin",
  "compatibilityLevel": "JAVA_17",
  "mixins": [
    "LivingEntityAccessor"
  ],
  "injectors": {
    "defaultRequire": 1
  }
}
EOF

cat > src/main/resources/assets/hachi/lang/zh_cn.json <<'EOF'
{
  "key.category.hachi": "『捌』斩击",
  "key.hachi.slash": "释放『捌』"
}
EOF

cat > src/main/resources/assets/hachi/lang/en_us.json <<'EOF'
{
  "key.category.hachi": "Hachi Slash",
  "key.hachi.slash": "Perform Hachi"
}
EOF

cat > src/main/java/com/example/hachi/HachiMod.java <<'EOF'
package com.example.hachi;

import net.fabricmc.api.ModInitializer;
import net.fabricmc.fabric.api.event.lifecycle.v1.ServerTickEvents;
import net.fabricmc.fabric.api.networking.v1.ServerPlayNetworking;
import net.minecraft.util.Identifier;

public class HachiMod implements ModInitializer {

    public static final String MOD_ID = "hachi";

    /** 客户端 -> 服务端：请求释放『捌』 */
    public static final Identifier SLASH_PACKET = new Identifier(MOD_ID, "slash");

    /** 服务端 -> 客户端：斩击命中信息（客户端据此渲染线条） */
    public static final Identifier SLASH_EFFECT_PACKET = new Identifier(MOD_ID, "slash_effect");

    @Override
    public void onInitialize() {
        // 接收斩击请求（无冷却，客户端每按一次发一个包）
        ServerPlayNetworking.registerGlobalReceiver(SLASH_PACKET,
                (server, player, handler, buf, responseSender) -> HachiSlash.performSlash(player));

        // 每 tick 自动斩落袭向玩家的远程攻击
        ServerTickEvents.END_SERVER_TICK.register(HachiSlash::autoDeflectProjectiles);
    }
}
EOF

cat > src/main/java/com/example/hachi/HachiSlash.java <<'EOF'
package com.example.hachi;

import com.example.hachi.mixin.LivingEntityAccessor;
import com.example.hachi.net.SlashEffectData;
import io.netty.buffer.Unpooled;
import net.fabricmc.fabric.api.networking.v1.PlayerLookup;
import net.fabricmc.fabric.api.networking.v1.ServerPlayNetworking;
import net.minecraft.entity.Entity;
import net.minecraft.entity.LivingEntity;
import net.minecraft.entity.damage.DamageSource;
import net.minecraft.entity.mob.MobEntity;
import net.minecraft.entity.player.PlayerEntity;
import net.minecraft.entity.projectile.ProjectileEntity;
import net.minecraft.network.PacketByteBuf;
import net.minecraft.server.MinecraftServer;
import net.minecraft.server.network.ServerPlayerEntity;
import net.minecraft.server.world.ServerWorld;
import net.minecraft.util.math.Box;
import net.minecraft.util.math.Vec3d;

import java.util.ArrayList;
import java.util.List;

public final class HachiSlash {

    /** 斩击范围：前方长 10 格 */
    public static final double LENGTH = 10.0;

    /** 斩击范围：宽 5 格 */
    public static final double WIDTH = 5.0;

    /** 斩击范围：高 3 格 */
    public static final double HEIGHT = 3.0;

    /** 伤害 = 当前生命值 × 5% */
    public static final float DAMAGE_RATIO = 0.05F;

    /** 是否对其他玩家生效 */
    public static final boolean HIT_PLAYERS = false;

    /** 自动斩落远程攻击的检测半径 */
    public static final double DEFLECT_RANGE = 6.0;

    private HachiSlash() {
    }

    // ================= 按键释放 =================
    public static void performSlash(ServerPlayerEntity player) {
        ServerWorld world = (ServerWorld) player.getWorld();

        Vec3d forward = Vec3d.fromPolar(0.0F, player.getYaw()).normalize();
        Vec3d side = new Vec3d(-forward.z, 0.0, forward.x);

        Vec3d start = player.getPos();
        Vec3d end = start.add(forward.multiply(LENGTH));

        Vec3d a = start.add(side.multiply(WIDTH / 2.0));
        Vec3d b = start.subtract(side.multiply(WIDTH / 2.0));
        Vec3d c = end.add(side.multiply(WIDTH / 2.0));
        Vec3d d = end.subtract(side.multiply(WIDTH / 2.0));

        double minX = Math.min(Math.min(a.x, b.x), Math.min(c.x, d.x));
        double maxX = Math.max(Math.max(a.x, b.x), Math.max(c.x, d.x));
        double minZ = Math.min(Math.min(a.z, b.z), Math.min(c.z, d.z));
        double maxZ = Math.max(Math.max(a.z, b.z), Math.max(c.z, d.z));

        Box box = new Box(minX, player.getY() - 0.5, minZ, maxX, player.getY() + HEIGHT, maxZ);

        List<SlashEffectData> effects = new ArrayList<>();

        // ---------- 1. 范围内所有生物 ----------
        // 注意：这里只做实体查询，不破坏方块；
        //      也不做视线检测，所以前方被墙挡住时依然能锁定并斩中。
        List<Entity> entities = world.getOtherEntities(player, box, e ->
                e instanceof LivingEntity living
                        && living.isAlive()
                        && living.isAttackable()
                        && (HIT_PLAYERS || !(living instanceof PlayerEntity)));

        for (Entity entity : entities) {
            LivingEntity living = (LivingEntity) entity;

            float amount = living.getHealth() * DAMAGE_RATIO;
            if (amount <= 0.0F) {
                continue;
            }

            applyUnblockable(living, amount);

            if (living instanceof MobEntity mob && mob.isAlive()) {
                mob.setTarget(player);
            }

            effects.add(SlashEffectData.of(entity));
        }

        // ---------- 2. 范围内的远程攻击 ----------
        List<Entity> projectiles = world.getOtherEntities(player, box,
                e -> e instanceof ProjectileEntity);

        for (Entity entity : projectiles) {
            if (((ProjectileEntity) entity).getOwner() == player) {
                continue;
            }
            effects.add(SlashEffectData.of(entity));
            entity.discard();
        }

        if (!effects.isEmpty()) {
            sendEffects(world, player.getPos(), effects);
        }
    }

    /**
     * 斩击无法被防御：
     *  1. magic 伤害源 —— 无视护甲；且没有 source 实体，盾牌无法格挡
     *  2. 清除受伤无敌帧 —— 连按时每一刀都真正结算
     *  3. 若仍被抗性等机制减免，直接强制扣除剩余生命
     */
    private static void applyUnblockable(LivingEntity living, float amount) {
        DamageSource source = living.getDamageSources().magic();

        // 创造模式 / 真正无敌的不处理
        if (living.isInvulnerableTo(source)) {
            return;
        }

        if (living instanceof LivingEntityAccessor accessor) {
            accessor.hachi$setTimeUntilRegen(0);
        }

        float before = living.getHealth();
        living.damage(source, amount);

        if (!living.isAlive()) {
            return;
        }

        // 掉血不足说明被减免了，补足到固定 5%
        float expected = Math.max(0.0F, before - amount);
        if (living.getHealth() - expected > 1.0E-3F) {
            living.setHealth(expected);
            if (expected <= 0.0F) {
                living.onDeath(source);
            }
        }
    }

    // ================= 自动斩落袭向玩家的远程攻击 =================
    public static void autoDeflectProjectiles(MinecraftServer server) {
        for (ServerPlayerEntity player : server.getPlayerManager().getPlayerList()) {
            ServerWorld world = (ServerWorld) player.getWorld();
            Box box = player.getBoundingBox().expand(DEFLECT_RANGE);

            List<Entity> projectiles =
                    world.getOtherEntities(player, box, e -> e instanceof ProjectileEntity);

            List<SlashEffectData> effects = null;

            for (Entity entity : projectiles) {
                ProjectileEntity projectile = (ProjectileEntity) entity;

                // 自己射出的不管
                if (projectile.getOwner() == player) {
                    continue;
                }

                Vec3d velocity = projectile.getVelocity();
                if (velocity.lengthSquared() < 1.0E-4) {
                    continue;
                }

                Vec3d toPlayer = player.getBoundingBox().getCenter().subtract(projectile.getPos());
                if (toPlayer.lengthSquared() < 1.0E-4) {
                    continue;
                }

                // 只有“朝玩家飞”的才斩
                double dot = velocity.normalize().dotProduct(toPlayer.normalize());
                if (dot < 0.75) {
                    continue;
                }

                if (effects == null) {
                    effects = new ArrayList<>();
                }
                effects.add(SlashEffectData.of(entity));
                entity.discard();
            }

            if (effects != null) {
                sendEffects(world, player.getPos(), effects);
            }
        }
    }

    // ================= 广播特效 =================
    private static void sendEffects(ServerWorld world, Vec3d center, List<SlashEffectData> effects) {
        for (ServerPlayerEntity viewer : PlayerLookup.around(world, center, 64.0)) {
            PacketByteBuf buf = new PacketByteBuf(Unpooled.buffer());
            buf.writeVarInt(effects.size());
            for (SlashEffectData effect : effects) {
                buf.writeVarInt(effect.entityId());
                buf.writeDouble(effect.x());
                buf.writeDouble(effect.y());
                buf.writeDouble(effect.z());
                buf.writeFloat(effect.width());
                buf.writeFloat(effect.height());
            }
            ServerPlayNetworking.send(viewer, HachiMod.SLASH_EFFECT_PACKET, buf);
        }
    }
}
EOF

cat > src/main/java/com/example/hachi/mixin/LivingEntityAccessor.java <<'EOF'
package com.example.hachi.mixin;

import net.minecraft.entity.LivingEntity;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.gen.Accessor;

@Mixin(LivingEntity.class)
public interface LivingEntityAccessor {

    /**
     * Yarn 1.20.1 中该字段名为 timeUntilRegen。
     * 若使用 Mojmap，字段名为 invulnerableTime，请自行修改。
     */
    @Accessor("timeUntilRegen")
    void hachi$setTimeUntilRegen(int ticks);
}
EOF

cat > src/main/java/com/example/hachi/net/SlashEffectData.java <<'EOF'
package com.example.hachi.net;

import net.minecraft.entity.Entity;

/** 一次斩击的落点信息（服务端 -> 客户端） */
public record SlashEffectData(int entityId, double x, double y, double z, float width, float height) {

    public static SlashEffectData of(Entity entity) {
        return new SlashEffectData(
                entity.getId(),
                entity.getX(), entity.getY(), entity.getZ(),
                entity.getWidth(), entity.getHeight());
    }
}EOF

cat > src/main/java/com/example/hachi/client/HachiClient.java <<'EOF'
package com.example.hachi.client;

import com.example.hachi.HachiMod;
import io.netty.buffer.Unpooled;
import net.fabricmc.api.ClientModInitializer;
import net.fabricmc.fabric.api.client.event.lifecycle.v1.ClientTickEvents;
import net.fabricmc.fabric.api.client.networking.v1.ClientPlayConnectionEvents;
import net.fabricmc.fabric.api.client.networking.v1.ClientPlayNetworking;
import net.fabricmc.fabric.api.client.rendering.v1.WorldRenderEvents;
import net.minecraft.network.PacketByteBuf;

import java.util.List;

public class HachiClient implements ClientModInitializer {

    @Override
    public void onInitializeClient() {
        HachiKeybindings.init();

        // 接收斩击命中信息 -> 生成线条数据
        ClientPlayNetworking.registerGlobalReceiver(HachiMod.SLASH_EFFECT_PACKET,
                (client, handler, buf, responseSender) -> {
                    List<SlashEffect.Raw> raws = SlashEffect.read(buf);
                    client.execute(() -> SlashEffects.add(raws));
                });

        // 按键 -> 发包（无冷却，可连按）
        ClientTickEvents.END_CLIENT_TICK.register(client -> {
            while (HachiKeybindings.SLASH.wasPressed()) {
                ClientPlayNetworking.send(HachiMod.SLASH_PACKET, new PacketByteBuf(Unpooled.buffer()));
            }
        });

        // 渲染线条
        WorldRenderEvents.AFTER_TRANSLUCENT.register(SlashRenderer::render);

        // 退出世界时清空
        ClientPlayConnectionEvents.DISCONNECT.register((handler, client) -> SlashEffects.clear());
    }
}
EOF

cat > src/main/java/com/example/hachi/client/HachiKeybindings.java <<'EOF'
package com.example.hachi.client;

import net.fabricmc.fabric.api.client.keybinding.v1.KeyBindingHelper;
import net.minecraft.client.option.KeyBinding;
import net.minecraft.client.util.InputUtil;
import org.lwjgl.glfw.GLFW;

public final class HachiKeybindings {

    public static final String CATEGORY = "category.hachi";

    public static KeyBinding SLASH;

    private HachiKeybindings() {
    }

    public static void init() {
        SLASH = KeyBindingHelper.registerKeyBinding(new KeyBinding(
                "key.hachi.slash",
                InputUtil.Type.KEYSYM,
                GLFW.GLFW_KEY_R,
                CATEGORY
        ));
    }
}
EOF

cat > src/main/java/com/example/hachi/client/SlashEffect.java <<'EOF'
package com.example.hachi.client;

import net.minecraft.network.PacketByteBuf;
import net.minecraft.util.math.Vec3d;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ThreadLocalRandom;

/**
 * 一次斩击落在某个实体身上的发光线条。
 * 线条坐标相对于实体脚底位置，纯客户端数据。
 */
public final class SlashEffect {

    /** 线条存活时间：2 tick（0.1 秒），伤害结算后立刻消失 */
    public static final int LIFETIME_TICKS = 2;

    public record Raw(int entityId, double x, double y, double z, float width, float height) {
    }

    /** isRed = true 表示红线（红光 + 黑芯），false 表示白线（纯白发光） */
    public record Line(Vec3d from, Vec3d to, boolean isRed) {
    }

    private final int entityId;
    private final double baseX;
    private final double baseY;
    private final double baseZ;
    private final long expireAt;
    private final List<Line> lines;

    private SlashEffect(int entityId, double baseX, double baseY, double baseZ,
                        long expireAt, List<Line> lines) {
        this.entityId = entityId;
        this.baseX = baseX;
        this.baseY = baseY;
        this.baseZ = baseZ;
        this.expireAt = expireAt;
        this.lines = lines;
    }

    public int entityId() {
        return entityId;
    }

    public double baseX() {
        return baseX;
    }

    public double baseY() {
        return baseY;
    }

    public double baseZ() {
        return baseZ;
    }

    public long expireAt() {
        return expireAt;
    }

    public List<Line> lines() {
        return lines;
    }

    /** 在实体身体范围内随机生成 1~2 条随机方向的线条 */
    public static SlashEffect create(Raw raw, long now) {
        ThreadLocalRandom random = ThreadLocalRandom.current();

        // ===== 根据生物模型大小调整 =====
        double bodyWidth = Math.max(0.25, raw.width());
        double bodyHeight = Math.max(0.30, raw.height());
        double size = Math.max(bodyWidth, bodyHeight);

        int count = random.nextBoolean() ? 1 : 2;
        List<Line> lines = new ArrayList<>(count);

        for (int i = 0; i < count; i++) {
            // 身体内随机取一点
            double cx = (random.nextDouble() - 0.5) * bodyWidth * 0.7;
            double cy = (0.20 + random.nextDouble() * 0.60) * bodyHeight;
            double cz = (random.nextDouble() - 0.5) * bodyWidth * 0.7;
            Vec3d center = new Vec3d(cx, cy, cz);

            // 球面均匀分布的随机方向
            double theta = random.nextDouble() * Math.PI * 2;
            double u = random.nextDouble() * 2.0 - 1.0;
            double phi = Math.acos(u);
            Vec3d direction = new Vec3d(
                    Math.sin(phi) * Math.cos(theta),
                    Math.cos(phi),
                    Math.sin(phi) * Math.sin(theta)).normalize();

            // ===== 长度与体型成正比：小怪短、大怪长 =====
            double length = Math.max(0.35, size * (0.60 + random.nextDouble() * 0.50));

            Vec3d from = center.add(direction.multiply(length * 0.5));
            Vec3d to = center.subtract(direction.multiply(length * 0.5));

            lines.add(new Line(from, to, random.nextBoolean()));
        }

        return new SlashEffect(raw.entityId(), raw.x(), raw.y(), raw.z(),
                now + LIFETIME_TICKS, lines);
    }

    public static List<Raw> read(PacketByteBuf buf) {
        int count = buf.readVarInt();
        List<Raw> list = new ArrayList<>(count);
        for (int i = 0; i < count; i++) {
            list.add(new Raw(
                    buf.readVarInt(),
                    buf.readDouble(), buf.readDouble(), buf.readDouble(),
                    buf.readFloat(), buf.readFloat()));
        }
        return list;
    }
}
EOF

cat > src/main/java/com/example/hachi/client/SlashEffects.java <<'EOF'
package com.example.hachi.client;

import net.minecraft.client.MinecraftClient;
import net.minecraft.client.world.ClientWorld;

import java.util.ArrayList;
import java.util.List;

public final class SlashEffects {

    private static final List<SlashEffect> EFFECTS = new ArrayList<>();

    private SlashEffects() {
    }

    public static void add(List<SlashEffect.Raw> raws) {
        ClientWorld world = MinecraftClient.getInstance().world;
        if (world == null) {
            return;
        }
        long now = world.getTime();
        for (SlashEffect.Raw raw : raws) {
            EFFECTS.add(SlashEffect.create(raw, now));
        }
    }

    public static List<SlashEffect> get() {
        return EFFECTS;
    }

    public static void clear() {
        EFFECTS.clear();
    }
}
EOF

cat > src/main/java/com/example/hachi/client/SlashRenderer.java <<'EOF'
package com.example.hachi.client;

import com.mojang.blaze3d.platform.GlStateManager;
import com.mojang.blaze3d.systems.RenderSystem;
import net.fabricmc.fabric.api.client.rendering.v1.WorldRenderContext;
import net.minecraft.client.MinecraftClient;
import net.minecraft.client.render.BufferBuilder;
import net.minecraft.client.render.GameRenderer;
import net.minecraft.client.render.Tessellator;
import net.minecraft.client.render.VertexFormat;
import net.minecraft.client.render.VertexFormats;
import net.minecraft.client.util.math.MatrixStack;
import net.minecraft.client.world.ClientWorld;
import net.minecraft.entity.Entity;
import net.minecraft.util.math.Vec3d;
import org.joml.Matrix4f;

import java.util.List;

public final class SlashRenderer {

    /** 内层核心线宽（格） */
    private static final double CORE_WIDTH = 0.055;

    /** 外层光晕线宽（格） */
    private static final double GLOW_WIDTH = 0.17;

    /** 沿长度方向切分段数 */
    private static final int SEGMENTS = 18;

    private SlashRenderer() {
    }

    public static void render(WorldRenderContext context) {
        ClientWorld world = MinecraftClient.getInstance().world;
        if (world == null) {
            return;
        }

        List<SlashEffect> effects = SlashEffects.get();
        long time = world.getTime();
        effects.removeIf(effect -> time >= effect.expireAt());
        if (effects.isEmpty()) {
            return;
        }

        MatrixStack matrices = context.matrixStack();
        if (matrices == null) {
            return;
        }

        Vec3d camera = context.camera().getPos();

        matrices.push();
        matrices.translate(-camera.x, -camera.y, -camera.z);
        Matrix4f matrix = matrices.peek().getPositionMatrix();

        RenderSystem.setShader(GameRenderer::getPositionColorProgram);
        RenderSystem.setShaderColor(1.0F, 1.0F, 1.0F, 1.0F);
        RenderSystem.enableBlend();
        RenderSystem.disableDepthTest();
        RenderSystem.depthMask(false);
        RenderSystem.disableCull();

        float tickDelta = MinecraftClient.getInstance().getTickDelta();

        // ================================================================
        // 第一遍：加法混合（发光层）
        //   红线 -> 红色光晕
        //   白线 -> 白色光晕 + 白色核心（整条纯白发光）
        // ================================================================
        RenderSystem.blendFuncSeparate(
                GlStateManager.SrcFactor.SRC_ALPHA, GlStateManager.DstFactor.ONE,
                GlStateManager.SrcFactor.ONE, GlStateManager.DstFactor.ZERO);

        BufferBuilder buffer = Tessellator.getInstance().getBuffer();
        buffer.begin(VertexFormat.DrawMode.TRIANGLES, VertexFormats.POSITION_COLOR);

        for (SlashEffect effect : effects) {
            Vec3d base = resolveBase(world, effect, tickDelta);
            for (SlashEffect.Line line : effect.lines()) {
                Vec3d from = base.add(line.from());
                Vec3d to = base.add(line.to());

                if (line.isRed()) {
                    // 红线：外层红色发光
                    addLens(buffer, matrix, from, to, camera, GLOW_WIDTH, 0.55F, 255, 40, 40);
                } else {
                    // 白线：外层 + 内层都是纯白发光
                    addLens(buffer, matrix, from, to, camera, GLOW_WIDTH, 0.55F, 255, 255, 255);
                    addLens(buffer, matrix, from, to, camera, CORE_WIDTH, 1.00F, 255, 255, 255);
                }
            }
        }

        Tessellator.getInstance().draw();

        // ================================================================
        // 第二遍：普通 alpha 混合（只有红线需要）
        //   红线的内层是纯黑，必须用普通混合画出来
        //   （加法混合下黑色 = 不产生任何颜色，画不出来）
        // ================================================================
        RenderSystem.blendFuncSeparate(
                GlStateManager.SrcFactor.SRC_ALPHA, GlStateManager.DstFactor.ONE_MINUS_SRC_ALPHA,
                GlStateManager.SrcFactor.ONE, GlStateManager.DstFactor.ZERO);

        buffer = Tessellator.getInstance().getBuffer();
        buffer.begin(VertexFormat.DrawMode.TRIANGLES, VertexFormats.POSITION_COLOR);

        for (SlashEffect effect : effects) {
            Vec3d base = resolveBase(world, effect, tickDelta);
            for (SlashEffect.Line line : effect.lines()) {
                if (!line.isRed()) {
                    continue;
                }
                Vec3d from = base.add(line.from());
                Vec3d to = base.add(line.to());
                // 纯黑内芯
                addLens(buffer, matrix, from, to, camera, CORE_WIDTH, 1.00F, 0, 0, 0);
            }
        }

        Tessellator.getInstance().draw();

        RenderSystem.enableCull();
        RenderSystem.depthMask(true);
        RenderSystem.enableDepthTest();
        RenderSystem.disableBlend();

        matrices.pop();
    }

    /**
     * 画一条「中间宽、两头尖」的扁平柳叶形。
     * 宽度 w(t) = maxWidth * sin(PI * t)，两端为 0（尖头）。
     * 用 dir × 指向相机 的向量作为宽度方向，保证扁平面始终正对镜头。
     */
    private static void addLens(BufferBuilder buffer, Matrix4f matrix,
                                Vec3d from, Vec3d to, Vec3d camera,
                                double maxWidth, float alpha,
                                int r, int g, int b) {
        Vec3d delta = to.subtract(from);
        double length = delta.length();
        if (length < 1.0E-4) {
            return;
        }

        Vec3d dir = delta.multiply(1.0 / length);
        Vec3d mid = from.add(to).multiply(0.5);
        Vec3d toCam = camera.subtract(mid).normalize();

        // 宽度方向：垂直于线、且垂直于视线 -> 扁平面正对相机
        Vec3d perp = dir.crossProduct(toCam);
        if (perp.lengthSquared() < 1.0E-6) {
            perp = dir.crossProduct(new Vec3d(0.0, 1.0, 0.0));
        }
        if (perp.lengthSquared() < 1.0E-6) {
            return;
        }
        perp = perp.normalize();

        int a = (int) (alpha * 255.0F);
        if (a <= 0) {
            return;
        }

        for (int i = 0; i < SEGMENTS; i++) {
            double t0 = (double) i / SEGMENTS;
            double t1 = (double) (i + 1) / SEGMENTS;
            double w0 = Math.sin(Math.PI * t0) * maxWidth * 0.5;
            double w1 = Math.sin(Math.PI * t1) * maxWidth * 0.5;

            Vec3d p0 = from.add(dir.multiply(length * t0));
            Vec3d p1 = from.add(dir.multiply(length * t1));

            Vec3d p0a = p0.add(perp.multiply(w0));
            Vec3d p0b = p0.subtract(perp.multiply(w0));
            Vec3d p1a = p1.add(perp.multiply(w1));
            Vec3d p1b = p1.subtract(perp.multiply(w1));

            // 两个三角形拼成一个梯形
            tri(buffer, matrix, p0a, p1a, p1b, r, g, b, a);
            tri(buffer, matrix, p0a, p1b, p0b, r, g, b, a);
        }
    }

    private static void tri(BufferBuilder buffer, Matrix4f matrix,
                            Vec3d p1, Vec3d p2, Vec3d p3,
                            int r, int g, int b, int a) {
        vertex(buffer, matrix, p1, r, g, b, a);
        vertex(buffer, matrix, p2, r, g, b, a);
        vertex(buffer, matrix, p3, r, g, b, a);
    }

    private static void vertex(BufferBuilder buffer, Matrix4f matrix, Vec3d pos,
                               int r, int g, int b, int a) {
        buffer.vertex(matrix, (float) pos.x, (float) pos.y, (float) pos.z)
                .color(r, g, b, a)
                .next();
    }

    /** 实体还活着就跟着走，否则停在斩击瞬间的位置 */
    private static Vec3d resolveBase(ClientWorld world, SlashEffect effect, float tickDelta) {
        Entity entity = world.getEntityById(effect.entityId());
        if (entity != null && entity.isAlive()) {
            return entity.getLerpedPos(tickDelta);
        }
        return new Vec3d(effect.baseX(), effect.baseY(), effect.baseZ());
    }
}
EOF

echo "全部文件生成完毕"
