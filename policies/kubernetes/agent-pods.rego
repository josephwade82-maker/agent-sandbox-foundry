package agentpods

import rego.v1

allowed_runtimes := {"gvisor", "kata"}

containers := array.concat(
	object.get(input.spec, "containers", []),
	object.get(input.spec, "initContainers", []),
)

deny contains msg if {
	not object.get(input.spec, "runtimeClassName", "") in allowed_runtimes
	msg := "spec.runtimeClassName must be gvisor or kata"
}

deny contains msg if {
	object.get(input.spec, "automountServiceAccountToken", true) != false
	msg := "spec.automountServiceAccountToken must be false"
}

deny contains msg if {
	object.get(input.spec, "enableServiceLinks", true) != false
	msg := "spec.enableServiceLinks must be false"
}

deny contains msg if {
	not valid_deadline
	msg := "spec.activeDeadlineSeconds must be set, greater than zero, and 600 or less"
}

valid_deadline if {
	is_number(input.spec.activeDeadlineSeconds)
	input.spec.activeDeadlineSeconds > 0
	input.spec.activeDeadlineSeconds <= 600
}

deny contains msg if {
	object.get(input.spec, "hostNetwork", false) == true
	msg := "spec.hostNetwork must not be true"
}

deny contains msg if {
	object.get(input.spec, "hostPID", false) == true
	msg := "spec.hostPID must not be true"
}

deny contains msg if {
	object.get(input.spec, "hostIPC", false) == true
	msg := "spec.hostIPC must not be true"
}

deny contains msg if {
	some volume in object.get(input.spec, "volumes", [])
	object.get(volume, "hostPath", null) != null
	msg := sprintf("volume %q must not use hostPath", [name(volume)])
}

deny contains msg if {
	some volume in object.get(input.spec, "volumes", [])
	object.get(volume, "secret", null) != null
	msg := sprintf("volume %q must not use secret", [name(volume)])
}

deny contains msg if {
	object.get(object.get(input.spec, "securityContext", {}), "runAsNonRoot", false) != true
	msg := "spec.securityContext.runAsNonRoot must be true"
}

deny contains msg if {
	pod_sc := object.get(input.spec, "securityContext", {})
	run_as_user := object.get(pod_sc, "runAsUser", null)
	is_number(run_as_user)
	run_as_user <= 0
	msg := "spec.securityContext.runAsUser must not be 0 or less"
}

deny contains msg if {
	seccomp := object.get(object.get(input.spec, "securityContext", {}), "seccompProfile", {})
	object.get(seccomp, "type", "") != "RuntimeDefault"
	msg := "spec.securityContext.seccompProfile.type must be RuntimeDefault"
}

deny contains msg if {
	some container in containers
	sc := object.get(container, "securityContext", {})
	object.get(sc, "runAsNonRoot", true) != true
	msg := sprintf("container %q must not set runAsNonRoot to false", [name(container)])
}

deny contains msg if {
	some container in containers
	sc := object.get(container, "securityContext", {})
	run_as_user := object.get(sc, "runAsUser", null)
	is_number(run_as_user)
	run_as_user <= 0
	msg := sprintf("container %q must not set runAsUser to 0 or less", [name(container)])
}

deny contains msg if {
	some container in containers
	sc := object.get(container, "securityContext", {})
	seccomp := object.get(sc, "seccompProfile", {})
	object.get(seccomp, "type", "RuntimeDefault") != "RuntimeDefault"
	msg := sprintf("container %q must not override seccompProfile.type", [name(container)])
}

deny contains msg if {
	some container in containers
	sc := object.get(container, "securityContext", {})
	object.get(sc, "readOnlyRootFilesystem", false) != true
	msg := sprintf("container %q must set readOnlyRootFilesystem to true", [name(container)])
}

deny contains msg if {
	some container in containers
	sc := object.get(container, "securityContext", {})
	object.get(sc, "allowPrivilegeEscalation", true) != false
	msg := sprintf("container %q must set allowPrivilegeEscalation to false", [name(container)])
}

deny contains msg if {
	some container in containers
	sc := object.get(container, "securityContext", {})
	object.get(sc, "privileged", false) == true
	msg := sprintf("container %q must not be privileged", [name(container)])
}

deny contains msg if {
	some container in containers
	sc := object.get(container, "securityContext", {})
	drops := object.get(object.get(sc, "capabilities", {}), "drop", [])
	not "ALL" in drops
	msg := sprintf("container %q must drop all capabilities", [name(container)])
}

deny contains msg if {
	some container in containers
	sc := object.get(container, "securityContext", {})
	adds := object.get(object.get(sc, "capabilities", {}), "add", [])
	count(adds) > 0
	msg := sprintf("container %q must not add capabilities", [name(container)])
}

deny contains msg if {
	some container in containers
	sc := object.get(container, "securityContext", {})
	object.get(sc, "procMount", "Default") != "Default"
	msg := sprintf("container %q must not set procMount to Unmasked", [name(container)])
}

deny contains msg if {
	some container in containers
	some port in object.get(container, "ports", [])
	host_port := object.get(port, "hostPort", 0)
	is_number(host_port)
	host_port > 0
	msg := sprintf("container %q must not use a host port", [name(container)])
}

deny contains msg if {
	some container in containers
	some kind in {"requests", "limits"}
	some resource in {"cpu", "memory"}
	value := object.get(object.get(object.get(container, "resources", {}), kind, {}), resource, null)
	not positive(value)
	msg := sprintf("container %q must set resources.%s.%s", [name(container), kind, resource])
}

deny contains msg if {
	some container in containers
	some env in object.get(container, "env", [])
	object.get(object.get(env, "valueFrom", {}), "secretKeyRef", null) != null
	msg := sprintf("container %q must not use secretKeyRef in env", [name(container)])
}

deny contains msg if {
	some container in containers
	some env_from in object.get(container, "envFrom", [])
	object.get(env_from, "secretRef", null) != null
	msg := sprintf("container %q must not use secretRef in envFrom", [name(container)])
}

name(container) := object.get(container, "name", "unnamed")

positive(value) if {
	is_number(value)
	value > 0
}

positive(value) if {
	is_string(value)
	num := regex.find_n(`^[0-9]+(\.[0-9]+)?`, value, 1)
	count(num) == 1
	to_number(num[0]) > 0
}
