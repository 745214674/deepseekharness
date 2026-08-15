# deepseekharness — DeepSeek Harness 图片识别修复补丁

针对 DSH 图片消息"识别不了 / 被吞 / 看不到发送状态"问题的修复集。
基于 `@deepseek-ai/dsh@0.1.0-rc.6`（2026-08-15 修复）。

## 问题根因

1. **图片转述模型过慢**：`qwen3.8-max` 转述单图实测 12–41s，`qwen-vl-max` 仅约 1.4s。
   慢转述导致图片消息延迟、易触发超时。
2. **转述失败吞消息**：转述失败时服务端直接拒绝整条 prompt
   （`attachment-error: Model does not support image input`），用户消息静默消失。
3. **图片排队无反馈**：图片消息进 next-turn 队列时，界面没有任何"发送中/排队中"提示。

## 补丁内容

| 文件 | 目标位置 | 作用 |
|---|---|---|
| `patches/dsh-host-apiproxy.index.js` | `node_modules/@deepseek-ai/dsh-host-apiproxy/lib/index.js` | 转述模型默认值 `qwen-vl-max`、超时 60s→120s、转述失败改为保留消息+提示而非拒绝 |
| `patches/dsh-client-ui-conversation.client.js` | `node_modules/@deepseek-ai/dsh-client-ui-conversation/lib/client.js` | 发送图片时立即显示"图片发送中，正在识别…"提示，完成后清除 |
| `config/cordis.patch.yml` | `~/.dsh/profiles/web/cordis.patch.yml` | vision-toolkit 模型 `qwen-vl-max`、超时 120s |

## 使用方法

### 首次安装（本机）
```bash
cd dsh-patches
./apply.sh
pkill -f "dsh web"; sleep 2; npm exec @deepseek-ai/dsh web
```

### 换机器 / 重装后
```bash
git clone https://github.com/745214674/deepseekharness.git dsh-patches
cd dsh-patches
./apply.sh
pkill -f "dsh web"; sleep 2; npm exec @deepseek-ai/dsh web
```

> 注意：`apply.sh` 会覆盖对应文件。若 dsh 升级到新版本（spec 变化导致
> npx 缓存目录变化），`apply.sh` 会自动探测新目录；若上游代码结构变化，
> 可能需要基于新版本重新制作补丁（见下）。

## 重新制作补丁（dsh 版本升级后）

```bash
# 1. 先记录原始文件（每次升级后重新生成）
# 原始: <新 npx 缓存>/node_modules/@deepseek-ai/dsh-host-apiproxy/lib/index.js
# 修复: 参照 patches/ 里的版本, 修改三处:
#   - model 默认值: "qwen3.8-max" -> "qwen-vl-max"
#   - AbortSignal.timeout(60000) -> timeout(120000)
#   - 转述失败 catch: 不再 return err(...), 改为替换图片块为失败提示文本

# 2. 复制新文件
cp <新缓存>/.../dsh-host-apiproxy/lib/index.js patches/dsh-host-apiproxy.index.js
cp <新缓存>/.../dsh-client-ui-conversation/lib/client.js patches/dsh-client-ui-conversation.client.js
```

## 验证

```bash
# 转述速度（本机网络实测）
python3 - <<'EOF'
import json, base64, urllib.request, time, yaml
d = yaml.safe_load(open('$HOME/.dsh/.credentials.yaml'))
cred = d['VISION_API_KEY']
img = open('$HOME/.dsh/attachments/v1/objects/94/94a7ee06c425cf8d3ba68ebcefd7f4bd996e3c26410bc3795fd66d927d3341f0','rb').read()
data_url = f"data:image/jpeg;base64,{base64.b64encode(img).decode()}"
body = {"model": "qwen-vl-max", "messages": [{"role":"user","content":[{"type":"image_url","image_url":{"url":data_url}},{"type":"text","text":"一句话描述"}]}]}
req = urllib.request.Request("https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions",
    data=json.dumps(body).encode(), headers={"Content-Type":"application/json","Authorization":f"Bearer {cred}"})
t0=time.time(); urllib.request.urlopen(req, timeout=60).read(); print(f"转述耗时: {time.time()-t0:.1f}s (应约 1-2s)")
