package agentpods_test

import data.agentpods
import rego.v1

valid_pod := {
	"apiVersion": "v1",
	"kind": "Pod",
	"metadata": {"name": "agent", "namespace": "agents"},
	"spec": {
		"runtimeClassName": "gvisor",
		"automountServiceAccountToken": false,
		"enableServiceLinks": false,
		"activeDeadlineSeconds": 600,
		"securityContext": {
			"runAsNonRoot": true,
			"seccompProfile": {"type": "RuntimeDefault"},
		},
		"containers": [{
			"name": "agent",
			"image": "example/agent:1",
			"securityContext": {
				"readOnlyRootFilesystem": true,
				"allowPrivilegeEscalation": false,
				"privileged": false,
				"capabilities": {"drop": ["ALL"]},
			},
			"resources": {
				"requests": {"cpu": 0.5, "memory": "256Mi"},
				"limits": {"cpu": 1, "memory": "512Mi"},
			},
			"env": [{"name": "MODE", "value": "test"}],
		}],
	},
}

test_valid_pod_allowed if {
	count(agentpods.deny) == 0 with input as valid_pod
}

test_kata_pod_allowed if {
	pod := json.patch(valid_pod, [{"op": "replace", "path": "/spec/runtimeClassName", "value": "kata"}])
	count(agentpods.deny) == 0 with input as pod
}

test_bad_runtime_class_denied if {
	pod := json.patch(valid_pod, [{"op": "replace", "path": "/spec/runtimeClassName", "value": "runc"}])
	denied(pod, "runtimeClassName")
}

test_missing_runtime_class_denied if {
	pod := json.patch(valid_pod, [{"op": "remove", "path": "/spec/runtimeClassName"}])
	denied(pod, "runtimeClassName")
}

test_automount_token_true_denied if {
	pod := json.patch(valid_pod, [{"op": "replace", "path": "/spec/automountServiceAccountToken", "value": true}])
	denied(pod, "automountServiceAccountToken")
}

test_missing_automount_token_denied if {
	pod := json.patch(valid_pod, [{"op": "remove", "path": "/spec/automountServiceAccountToken"}])
	denied(pod, "automountServiceAccountToken")
}

test_service_links_true_denied if {
	pod := json.patch(valid_pod, [{"op": "replace", "path": "/spec/enableServiceLinks", "value": true}])
	denied(pod, "enableServiceLinks")
}

test_missing_deadline_denied if {
	pod := json.patch(valid_pod, [{"op": "remove", "path": "/spec/activeDeadlineSeconds"}])
	denied(pod, "activeDeadlineSeconds")
}

test_zero_deadline_denied if {
	pod := json.patch(valid_pod, [{"op": "replace", "path": "/spec/activeDeadlineSeconds", "value": 0}])
	denied(pod, "activeDeadlineSeconds")
}

test_deadline_above_cap_denied if {
	pod := json.patch(valid_pod, [{"op": "replace", "path": "/spec/activeDeadlineSeconds", "value": 601}])
	denied(pod, "activeDeadlineSeconds")
}

test_host_network_denied if {
	pod := json.patch(valid_pod, [{"op": "add", "path": "/spec/hostNetwork", "value": true}])
	denied(pod, "hostNetwork")
}

test_host_pid_denied if {
	pod := json.patch(valid_pod, [{"op": "add", "path": "/spec/hostPID", "value": true}])
	denied(pod, "hostPID")
}

test_host_ipc_denied if {
	pod := json.patch(valid_pod, [{"op": "add", "path": "/spec/hostIPC", "value": true}])
	denied(pod, "hostIPC")
}

test_host_port_denied if {
	pod := json.patch(valid_pod, [{
		"op": "add",
		"path": "/spec/containers/0/ports",
		"value": [{"containerPort": 8080, "hostPort": 8080}],
	}])
	denied(pod, "host port")
}

test_added_capability_denied if {
	pod := json.patch(valid_pod, [{
		"op": "add",
		"path": "/spec/containers/0/securityContext/capabilities/add",
		"value": ["NET_ADMIN"],
	}])
	denied(pod, "must not add capabilities")
}

test_proc_mount_unmasked_denied if {
	pod := json.patch(valid_pod, [{
		"op": "add",
		"path": "/spec/containers/0/securityContext/procMount",
		"value": "Unmasked",
	}])
	denied(pod, "procMount")
}

test_pod_run_as_user_zero_denied if {
	pod := json.patch(valid_pod, [{
		"op": "add",
		"path": "/spec/securityContext/runAsUser",
		"value": 0,
	}])
	denied(pod, "spec.securityContext.runAsUser")
}

test_host_path_volume_denied if {
	pod := json.patch(valid_pod, [{
		"op": "add",
		"path": "/spec/volumes",
		"value": [{"name": "host", "hostPath": {"path": "/"}}],
	}])
	denied(pod, "hostPath")
}

test_secret_volume_denied if {
	pod := json.patch(valid_pod, [{
		"op": "add",
		"path": "/spec/volumes",
		"value": [{"name": "creds", "secret": {"secretName": "agent-secret"}}],
	}])
	denied(pod, "must not use secret")
}

test_zero_string_resource_denied if {
	pod := json.patch(valid_pod, [{"op": "replace", "path": "/spec/containers/0/resources/requests/cpu", "value": "0"}])
	denied(pod, "resources.requests.cpu")
}

test_zero_millicpu_string_resource_denied if {
	pod := json.patch(valid_pod, [{"op": "replace", "path": "/spec/containers/0/resources/limits/memory", "value": "0Mi"}])
	denied(pod, "resources.limits.memory")
}

test_container_run_as_non_root_false_denied if {
	pod := json.patch(valid_pod, [{"op": "add", "path": "/spec/containers/0/securityContext/runAsNonRoot", "value": false}])
	denied(pod, "runAsNonRoot")
}

test_container_run_as_user_zero_denied if {
	pod := json.patch(valid_pod, [{"op": "add", "path": "/spec/containers/0/securityContext/runAsUser", "value": 0}])
	denied(pod, "runAsUser")
}

test_container_seccomp_unconfined_denied if {
	pod := json.patch(valid_pod, [{
		"op": "add",
		"path": "/spec/containers/0/securityContext/seccompProfile",
		"value": {"type": "Unconfined"},
	}])
	denied(pod, "seccompProfile")
}

test_missing_run_as_non_root_denied if {
	pod := json.patch(valid_pod, [{"op": "replace", "path": "/spec/securityContext/runAsNonRoot", "value": false}])
	denied(pod, "runAsNonRoot")
}

test_missing_seccomp_profile_denied if {
	pod := json.patch(valid_pod, [{"op": "remove", "path": "/spec/securityContext/seccompProfile"}])
	denied(pod, "seccompProfile")
}

test_writable_root_denied if {
	pod := json.patch(valid_pod, [{"op": "replace", "path": "/spec/containers/0/securityContext/readOnlyRootFilesystem", "value": false}])
	denied(pod, "readOnlyRootFilesystem")
}

test_privilege_escalation_denied if {
	pod := json.patch(valid_pod, [{"op": "replace", "path": "/spec/containers/0/securityContext/allowPrivilegeEscalation", "value": true}])
	denied(pod, "allowPrivilegeEscalation")
}

test_privileged_container_denied if {
	pod := json.patch(valid_pod, [{"op": "replace", "path": "/spec/containers/0/securityContext/privileged", "value": true}])
	denied(pod, "privileged")
}

test_missing_capability_drop_denied if {
	pod := json.patch(valid_pod, [{"op": "remove", "path": "/spec/containers/0/securityContext/capabilities"}])
	denied(pod, "drop all capabilities")
}

test_missing_resource_limits_denied if {
	pod := json.patch(valid_pod, [{"op": "remove", "path": "/spec/containers/0/resources/limits"}])
	denied(pod, "resources.limits")
}

test_zero_resource_request_denied if {
	pod := json.patch(valid_pod, [{"op": "replace", "path": "/spec/containers/0/resources/requests/cpu", "value": 0}])
	denied(pod, "resources.requests.cpu")
}

test_secret_env_denied if {
	pod := json.patch(valid_pod, [{
		"op": "add",
		"path": "/spec/containers/0/env/-",
		"value": {"name": "TOKEN", "valueFrom": {"secretKeyRef": {"name": "agent-secret", "key": "token"}}},
	}])
	denied(pod, "secretKeyRef")
}

test_secret_env_from_denied if {
	pod := json.patch(valid_pod, [{
		"op": "add",
		"path": "/spec/containers/0/envFrom",
		"value": [{"secretRef": {"name": "agent-secret"}}],
	}])
	denied(pod, "secretRef")
}

test_bad_init_container_denied if {
	pod := json.patch(valid_pod, [{
		"op": "add",
		"path": "/spec/initContainers",
		"value": [{
			"name": "setup",
			"image": "example/setup:1",
			"securityContext": {
				"readOnlyRootFilesystem": false,
				"allowPrivilegeEscalation": false,
				"capabilities": {"drop": ["ALL"]},
			},
			"resources": {
				"requests": {"cpu": 0.1, "memory": "64Mi"},
				"limits": {"cpu": 0.2, "memory": "128Mi"},
			},
		}],
	}])
	denied(pod, "readOnlyRootFilesystem")
}

denied(pod, fragment) if {
	msgs := agentpods.deny with input as pod
	some msg in msgs
	contains(msg, fragment)
}
