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
	msg := "spec.activeDeadlineSeconds must be set and greater than zero"
}

valid_deadline if {
	is_number(input.spec.activeDeadlineSeconds)
	input.spec.activeDeadlineSeconds > 0
}

deny contains msg if {
	object.get(object.get(input.spec, "securityContext", {}), "runAsNonRoot", false) != true
	msg := "spec.securityContext.runAsNonRoot must be true"
}

deny contains msg if {
	seccomp := object.get(object.get(input.spec, "securityContext", {}), "seccompProfile", {})
	object.get(seccomp, "type", "") != "RuntimeDefault"
	msg := "spec.securityContext.seccompProfile.type must be RuntimeDefault"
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
	value != ""
}
