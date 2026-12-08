# 一键把 OpenTune 推到 GitHub 并触发 IPA 云编译
# 用法：在 Git Bash 里执行  bash push_and_build.sh <你的GitHub用户名> <仓库名>
set -e
USER_NAME=${1:?请输入 GitHub 用户名}
REPO=${2:-OpenTune}
ROOT="$(cd "$(dirname "$0")" && pwd)/.."

cd "$ROOT"
if [ ! -d .git ]; then
  git init -q
  git branch -M main
fi
git add OpenTune .github 2>/dev/null || git add .
git -c user.name="OpenTune" -c user.email="dev@opentune.local" commit -q -m "OpenTune: multi-source iOS music player" || true

git remote remove origin 2>/dev/null || true
git remote add origin "https://github.com/$USER_NAME/$REPO.git"

echo "即将推送到 https://github.com/$USER_NAME/$REPO"
echo "如果仓库还没建，先在 https://github.com/new 建一个空仓库（不要勾 README）"
git push -u origin main

echo ""
echo "完成。打开 Actions 页面看编译进度："
echo "  https://github.com/$USER_NAME/$REPO/actions"
echo "编译约 4-6 分钟，跑完后在 run 页面底部 Artifacts 里下载 OpenTune-ipa"
