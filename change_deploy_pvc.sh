#!/bin/bash
# -----------------------------------------------------------------------------
# Script Name:    change_deploy_pvc.sh
# Description:    修改K8S deployment 服务的PVC，可以同时修改多个服务。
# Author:         Armin (luwusre@gmail.com)
# Created:        2026年3月11日17:13:57
# Last Modified:  2026年3月11日17:13:57
# Version:        
# -----------------------------------------------------------------------------



# ==========================
# 固定参数（根据实际修改）
# ==========================
NAMESPACE="xxxx"
OLD_PVC="old-pvc-name"
NEW_PVC="new-pvc-name"
BACKUP_DIR="deploy_backup"


###########日志函数###############
#日志级别 debug-1, info-2, warn-3, error-4, always-5
LOG_LEVEL=1

#日志文件
LOG_FILE=/tmp/$(basename ${0/.sh/})_$(date +%Y%m%d).log

#调试日志
function log_debug() {
    content="[DEBUG] $(date '+%Y-%m-%d %H:%M:%S') $*"
    [ $LOG_LEVEL -le 1 ] && echo $content >>$LOG_FILE && echo -e "\033[32m" ${content} "\033[0m"
}
#信息日志
function log_info() {
    content="[INFO] $(date '+%Y-%m-%d %H:%M:%S') $*"
    [ $LOG_LEVEL -le 2 ] && echo $content >>$LOG_FILE && echo -e "\033[32m" ${content} "\033[0m"
}
#警告日志
function log_warn() {
    content="[WARN] $(date '+%Y-%m-%d %H:%M:%S') $*"
    [ $LOG_LEVEL -le 3 ] && echo $content >>$LOG_FILE && echo -e "\033[33m" ${content} "\033[0m"
}
#错误日志
function log_err() {
    content="[ERROR] $(date '+%Y-%m-%d %H:%M:%S') $*"
    [ $LOG_LEVEL -le 4 ] && echo $content >>$LOG_FILE && echo -e "\033[31m" ${content} "\033[0m"
    qiwei_message_error "$*"
    exit 2
}
#一直都会打印的日志
function log_always() {
    content="[ALWAYS] $(date '+%Y-%m-%d %H:%M:%S') $*"
    [ $LOG_LEVEL -le 5 ] && echo $content >>$LOG_FILE && echo -e "\033[32m" ${content} "\033[0m"
}


# ==========================
# 参数校验
# ==========================
if [ -z "$1" ]; then
  echo "用法: $0 service1 或 service1,service2"
  exit 1
fi

mkdir -p ${BACKUP_DIR}

IFS=',' read -ra SERVICES <<< "$1"

for SERVICE in "${SERVICES[@]}"
do
  log_info "=============================="
  log_info "开始处理: $SERVICE"
  log_info "=============================="

  # 判断 deployment 是否存在
  kubectl -n ${NAMESPACE} get deploy ${SERVICE} &>/dev/null
  if [ $? -ne 0 ]; then
    log_warn "Deployment ${SERVICE} 不存在，跳过"
    continue
  fi

  # 备份
  BACKUP_FILE="${BACKUP_DIR}/${SERVICE}_$(date +%Y%m%d%H%M%S).yaml"
  kubectl -n ${NAMESPACE} get deploy ${SERVICE} -o yaml > ${BACKUP_FILE}
  log_info "已备份到: ${BACKUP_FILE}"

  # 查找 volume index
  INDEX=$(kubectl -n ${NAMESPACE} get deploy ${SERVICE} -o json | jq -r '
    .spec.template.spec.volumes
    | to_entries[]
    | select(.value.persistentVolumeClaim.claimName=="'"${OLD_PVC}"'")
    | .key
  ')

  if [ -z "$INDEX" ]; then
    log_warn "未找到使用 ${OLD_PVC} 的 volume，跳过"
    continue
  fi

  log_info "找到 volume index: ${INDEX}"

  # 执行 patch
  kubectl -n ${NAMESPACE} patch deploy ${SERVICE} --type=json -p="[
    {
      \"op\": \"replace\",
      \"path\": \"/spec/template/spec/volumes/${INDEX}/persistentVolumeClaim/claimName\",
      \"value\": \"${NEW_PVC}\"
    }
  ]"

  if [ $? -ne 0 ]; then
    log_err "修改失败，请检查"
    continue
  fi

  log_info "修改完成，等待 rollout..."

  # kubectl -n ${NAMESPACE} rollout status deploy ${SERVICE}
done

log_info "=============================="
log_info "全部处理完成"
log_info "=============================="
