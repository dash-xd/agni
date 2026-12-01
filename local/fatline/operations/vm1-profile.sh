#!/usr/bin/env bash
# Fatline VM1 adapter. Guest identity and lifecycle policy belong to Agni.
[[ "${DEPLOYMENT:-vm1}" == vm1 ]] || {
  printf 'AGNI_DEPLOYMENT=blocked reason=unsupported-deployment:%s\n' "${DEPLOYMENT}" >&2
  return 2
}
profile_scope=fatline-arm-vm1
guest_instance=${GUEST_VM_INSTANCE:-starwisp}
guest_user=${GUEST_SSH_USER:-wisp}
guest_port=${GUEST_SSH_PORT:-2222}
guest_key=${GUEST_SSH_KEY:-"$HOME/.ssh/starwisp-test"}
guest_state=${GUEST_STATE_ROOT:-"$HOME/.local/state/nix-xd/coreos"}
guest_host=${GUEST_SSH_HOST:-127.0.0.1}
guest_target='#vm1-probot-guest-stage'
