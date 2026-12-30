# The checker. Tools, rules and scripts travel together, so a build downloads nothing and a pull request can't swap anything.
FROM public.ecr.aws/amazonlinux/amazonlinux:2023 AS tools
RUN dnf install -y -q tar gzip unzip
WORKDIR /tools
ADD --checksum=sha256:fa82fb1b08354573467557f33e6a15e7f9e1bba74eb15492f151ca27525d2acc https://releases.hashicorp.com/terraform/1.13.3/terraform_1.13.3_linux_arm64.zip terraform.zip
ADD --checksum=sha256:218c682e110ae7e826dc14a746a6f9b43eb782643dbe730b771fd305634e3f47 https://github.com/open-policy-agent/conftest/releases/download/v0.71.1/conftest_0.71.1_Linux_arm64.tar.gz conftest.tar.gz
RUN unzip -q terraform.zip terraform && tar -xzf conftest.tar.gz conftest

FROM tools AS providers
# Only these providers can be used. Anything else, such as one that runs commands, fails before the plan starts.
COPY checker/providers.tf providers/
RUN ./terraform -chdir=providers providers mirror -platform=linux_arm64 /mirror

FROM public.ecr.aws/amazonlinux/amazonlinux:2023 AS test
ADD --checksum=sha256:74ebcc877967025eefbf609436ae620470ddb6a504547d577b717c5610fc85c5 --chmod=755 https://github.com/open-policy-agent/opa/releases/download/v1.23.3/opa_linux_arm64_static /usr/local/bin/opa
ADD --checksum=sha256:329e515b2f3d9a12ae708224bfb109e679c1edbc0d91f2f95c763a7df111a549 --chmod=755 https://github.com/open-policy-agent/regal/releases/download/v0.45.0/regal_Linux_arm64 /usr/local/bin/regal
COPY --from=tools /tools/conftest /usr/local/bin/
WORKDIR /guardrails
COPY .regal .regal
COPY policy policy
COPY data data
RUN opa fmt --fail --list policy && opa check --strict policy && regal lint policy
RUN opa test policy data
RUN conftest test data/exceptions.yaml --policy policy --namespace exceptions_file
RUN touch /passed

FROM public.ecr.aws/amazonlinux/amazonlinux:2023
RUN dnf install -y -q jq findutils && dnf clean all
COPY --from=test /passed /guardrails/passed
COPY --from=tools /tools/terraform /tools/conftest /usr/local/bin/
COPY --from=providers /mirror /mirror
COPY checker/terraform.rc /etc/terraform.rc
COPY checker/*.sh /guardrails/checker/
COPY policy /guardrails/policy
COPY data /guardrails/data
ENV TF_CLI_CONFIG_FILE=/etc/terraform.rc GUARDRAILS=/guardrails
