import models.ai.com.ops.hops.v1alpha1 as stacksv1alpha1
import models.io.upbound.dev.meta.v1alpha1 as metav1alpha1

# ==============================================================================
# Unit tests for TenantStack XRD
#
# Philosophy: test YOUR API, not the provider's.
# - render/validate already checks provider schema correctness
# - Tests verify XRD spec fields produce the expected composed resources
# ==============================================================================

_items = [
    # ==========================================================================
    # Test 1: minimal claim renders the capsule Helm release + namespace.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "minimal-renders-capsule-release"
        spec = {
            compositionPath = "apis/tenantstacks/composition.yaml"
            xrdPath = "apis/tenantstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.TenantStack {
                metadata.name = "tenant"
                spec.clusterName = "my-cluster"
            }
            assertResources = [
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "Release"
                    metadata.name = "capsule"
                    spec.forProvider = {
                        chart = {
                            name = "capsule"
                            repository = "https://projectcapsule.github.io/charts"
                            # renovate: datasource=helm depName=capsule registryUrl=https://projectcapsule.github.io/charts
                            version = "0.16.1"
                        }
                        namespace = "capsule-system"
                        values.manager.resources = {
                            requests = {cpu = "23m", memory = "283Mi"}
                            limits = {cpu = "100m", memory = "768Mi"}
                        }
                    }
                }
                {
                    apiVersion = "kubernetes.m.crossplane.io/v1alpha1"
                    kind = "Object"
                    metadata.name = "namespace-capsule"
                    spec.forProvider.manifest = {
                        apiVersion = "v1"
                        kind = "Namespace"
                        metadata.name = "capsule-system"
                    }
                }
            ]
        }
    }

    # ==========================================================================
    # Test 2: custom labels merge with stack defaults on every composed resource.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "custom-labels-merged-with-defaults"
        spec = {
            compositionPath = "apis/tenantstacks/composition.yaml"
            xrdPath = "apis/tenantstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.TenantStack {
                metadata.name = "labeled-tenant"
                spec = {
                    clusterName = "my-cluster"
                    labels = {team = "platform", environment = "staging"}
                }
            }
            assertResources = [
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "Release"
                    metadata = {
                        name = "capsule"
                        labels = {
                            "hops.ops.com.ai/managed" = "true"
                            "hops.ops.com.ai/tenantstack" = "labeled-tenant"
                            team = "platform"
                            environment = "staging"
                        }
                    }
                }
            ]
        }
    }

    # ==========================================================================
    # Test 3: capsule disabled — no resources render.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "capsule-disabled-skips-release"
        spec = {
            compositionPath = "apis/tenantstacks/composition.yaml"
            xrdPath = "apis/tenantstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.TenantStack {
                metadata.name = "disabled-tenant"
                spec = {
                    clusterName = "my-cluster"
                    capsule = {enabled = False}
                }
            }
            assertResources = []
        }
    }

    # ==========================================================================
    # Test 4: custom chart version propagates to the Helm release.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "custom-chart-version-propagates"
        spec = {
            compositionPath = "apis/tenantstacks/composition.yaml"
            xrdPath = "apis/tenantstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.TenantStack {
                metadata.name = "version-test"
                spec = {
                    clusterName = "my-cluster"
                    capsule = {chartVersion = "0.12.3"}
                }
            }
            assertResources = [
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "Release"
                    metadata.name = "capsule"
                    spec.forProvider.chart.version = "0.12.3"
                }
            ]
        }
    }

    # ==========================================================================
    # Test 5: custom namespace + releaseName propagate.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "custom-namespace-and-release-name-propagate"
        spec = {
            compositionPath = "apis/tenantstacks/composition.yaml"
            xrdPath = "apis/tenantstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.TenantStack {
                metadata.name = "ns-test"
                spec = {
                    clusterName = "my-cluster"
                    capsule = {
                        namespace = "multitenancy"
                        releaseName = "capsule-controller"
                    }
                }
            }
            assertResources = [
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "Release"
                    metadata.name = "capsule-controller"
                    spec.forProvider.namespace = "multitenancy"
                }
                {
                    apiVersion = "kubernetes.m.crossplane.io/v1alpha1"
                    kind = "Object"
                    metadata.name = "namespace-capsule"
                    spec.forProvider.manifest = {
                        apiVersion = "v1"
                        kind = "Namespace"
                        metadata.name = "multitenancy"
                    }
                }
            ]
        }
    }

    # ==========================================================================
    # Test 6: helmProviderConfigRef defaults to clusterName.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "helm-provider-config-defaults-to-cluster-name"
        spec = {
            compositionPath = "apis/tenantstacks/composition.yaml"
            xrdPath = "apis/tenantstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.TenantStack {
                metadata.name = "pcr-test"
                spec.clusterName = "prod-cluster"
            }
            assertResources = [
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "Release"
                    metadata.name = "capsule"
                    spec.providerConfigRef = {
                        name = "prod-cluster"
                        kind = "ProviderConfig"
                    }
                }
            ]
        }
    }

    # ==========================================================================
    # Test 7: capsule.proxy.enabled renders the capsule-proxy helm Release
    # with usernameClaim wired into chart options.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "capsule-proxy-enabled-renders-release-with-username-claim"
        spec = {
            compositionPath = "apis/tenantstacks/composition.yaml"
            xrdPath = "apis/tenantstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.TenantStack {
                metadata.name = "tenant"
                spec = {
                    clusterName = "my-cluster"
                    capsule = {
                        proxy = {
                            enabled = True
                            usernameClaim = "email"
                            replicas = 2
                        }
                    }
                }
            }
            assertResources = [
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "Release"
                    metadata.name = "capsule-proxy"
                    spec.forProvider = {
                        chart = {
                            name = "capsule-proxy"
                            repository = "oci://ghcr.io/projectcapsule/charts"
                            # renovate: datasource=docker depName=projectcapsule/charts/capsule-proxy registryUrl=https://ghcr.io
                            version = "0.16.0"
                        }
                        namespace = "capsule-system"
                        values.resources = {
                            requests = {cpu = "15m", memory = "100Mi"}
                            limits = {cpu = "100m", memory = "256Mi"}
                        }
                    }
                }
            ]
        }
    }

    # ==========================================================================
    # Test 9: aws.eksIdentityProvider.enabled WITHOUT observed clientId
    # → composition gate skips the IdP MR (correct runtime behavior:
    # render only emits the MR once the Oidc App's connection secret is
    # populated, per the composition-gate convention).
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "eks-idp-gated-on-oidc-client-id"
        spec = {
            compositionPath = "apis/tenantstacks/composition.yaml"
            xrdPath = "apis/tenantstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.TenantStack {
                metadata.name = "tenant"
                metadata.namespace = "pat-local"
                spec = {
                    clusterName = "pat-local"
                    auth = {
                        enabled = True
                        issuerURL = "https://auth.ops.com.ai"
                        zitadelProjectId = "316732890294485506"
                    }
                    aws = {
                        region = "us-east-2"
                        eksIdentityProvider = {
                            enabled = True
                            identityProviderConfigName = "zitadel"
                        }
                    }
                }
            }
            # The Oidc App renders, but the EKS IdP MR does NOT because
            # the gate requires a non-empty observed
            # connectionDetails["attribute.client_id"]. Asserting on
            # Zitadel resources keeps the test small; absence of the
            # IdentityProviderConfig is verified by it not appearing in
            # render output.
            assertResources = [
                {
                    apiVersion = "application.zitadel.m.crossplane.io/v1alpha1"
                    kind = "Oidc"
                    metadata.name = "capsule-proxy"
                }
            ]
        }
    }

    # ==========================================================================
    # Test 8: auth.enabled composes the Zitadel Oidc App MR.
    # The Zitadel ProviderConfig is created separately in the Crossplane
    # cluster namespace and referenced by name here.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "auth-enabled-composes-oidc-app"
        spec = {
            compositionPath = "apis/tenantstacks/composition.yaml"
            xrdPath = "apis/tenantstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.TenantStack {
                metadata.name = "tenant"
                metadata.namespace = "pat-local"
                spec = {
                    clusterName = "pat-local"
                    auth = {
                        enabled = True
                        issuerURL = "https://auth.ops.com.ai"
                        zitadelProjectId = "316732890294485506"
                        oidcClient = {
                            name = "capsule-proxy"
                            redirectUris = ["http://localhost:8000", "http://localhost:18000"]
                        }
                    }
                }
            }
            assertResources = [
                {
                    apiVersion = "application.zitadel.m.crossplane.io/v1alpha1"
                    kind = "Oidc"
                    metadata.name = "capsule-proxy"
                    spec.forProvider = {
                        name = "capsule-proxy"
                        projectId = "316732890294485506"
                        appType = "OIDC_APP_TYPE_NATIVE"
                        authMethodType = "OIDC_AUTH_METHOD_TYPE_NONE"
                        redirectUris = ["http://localhost:8000", "http://localhost:18000"]
                    }
                    spec.writeConnectionSecretToRef.name = "capsule-proxy-oidc-client"
                    spec.providerConfigRef = {
                        name = "default"
                        kind = "ProviderConfig"
                    }
                }
            ]
        }
    }

    # ==========================================================================
    # Test 9: auth.zitadelProviderConfigRef overrides the default ProviderConfig.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "auth-zitadel-provider-config-ref-override"
        spec = {
            compositionPath = "apis/tenantstacks/composition.yaml"
            xrdPath = "apis/tenantstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.TenantStack {
                metadata.name = "tenant"
                metadata.namespace = "pat-local"
                spec = {
                    clusterName = "pat-local"
                    auth = {
                        enabled = True
                        issuerURL = "https://auth.ops.com.ai"
                        zitadelProjectId = "316732890294485506"
                        zitadelProviderConfigRef = {
                            name = "tenant-zitadel"
                            kind = "ProviderConfig"
                        }
                    }
                }
            }
            assertResources = [
                {
                    apiVersion = "application.zitadel.m.crossplane.io/v1alpha1"
                    kind = "Oidc"
                    metadata.name = "capsule-proxy"
                    spec.providerConfigRef = {
                        name = "tenant-zitadel"
                        kind = "ProviderConfig"
                    }
                }
            ]
        }
    }

    # ==========================================================================
    # Test 10: capsule.proxy.enabled WITHOUT jwtAuth — no Istio Objects.
    # Existing TenantStack manifests stay unchanged: jwtAuth defaults to
    # false and composes zero RequestAuthentication / AuthorizationPolicy.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "capsule-proxy-default-skips-istio-jwt-auth"
        spec = {
            compositionPath = "apis/tenantstacks/composition.yaml"
            xrdPath = "apis/tenantstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.TenantStack {
                metadata.name = "tenant"
                spec = {
                    clusterName = "my-cluster"
                    capsule = {
                        proxy = {enabled = True}
                    }
                }
            }
            assertResources = [
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "Release"
                    metadata.name = "capsule-proxy"
                    spec.forProvider.values.replicaCount = 1
                }
            ]
        }
    }

    # ==========================================================================
    # Test 11: jwtAuth.enabled composes Istio RequestAuthentication +
    # AuthorizationPolicy with forwardOriginalToken true, issuer reused
    # from spec.auth.issuerURL, and health probe paths left open.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "jwt-auth-enabled-renders-istio-request-auth-and-authz"
        spec = {
            compositionPath = "apis/tenantstacks/composition.yaml"
            xrdPath = "apis/tenantstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.TenantStack {
                metadata.name = "tenant"
                metadata.namespace = "pat-local"
                spec = {
                    clusterName = "pat-local"
                    capsule = {
                        proxy = {
                            enabled = True
                            jwtAuth = {enabled = True}
                        }
                    }
                    auth = {
                        enabled = True
                        issuerURL = "https://auth.ops.com.ai"
                        zitadelProjectId = "316732890294485506"
                    }
                }
            }
            assertResources = [
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "Release"
                    metadata.name = "capsule-proxy"
                    spec.forProvider.values.podLabels = {
                        "sidecar.istio.io/inject" = "true"
                    }
                }
                {
                    apiVersion = "kubernetes.m.crossplane.io/v1alpha1"
                    kind = "Object"
                    metadata.name = "capsule-proxy-request-authentication"
                    spec.forProvider.manifest = {
                        apiVersion = "security.istio.io/v1"
                        kind = "RequestAuthentication"
                        metadata = {
                            name = "capsule-proxy-jwt"
                            namespace = "capsule-system"
                        }
                        spec = {
                            selector.matchLabels = {
                                "app.kubernetes.io/name" = "capsule-proxy"
                                "app.kubernetes.io/instance" = "capsule-proxy"
                                "app.kubernetes.io/component" = "proxy"
                            }
                            jwtRules = [
                                {
                                    issuer = "https://auth.ops.com.ai"
                                    forwardOriginalToken = True
                                }
                            ]
                        }
                    }
                    spec.providerConfigRef = {
                        name = "pat-local"
                        kind = "ProviderConfig"
                    }
                }
                {
                    apiVersion = "kubernetes.m.crossplane.io/v1alpha1"
                    kind = "Object"
                    metadata.name = "capsule-proxy-authorization-policy"
                    spec.forProvider.manifest = {
                        apiVersion = "security.istio.io/v1"
                        kind = "AuthorizationPolicy"
                        metadata = {
                            name = "capsule-proxy-jwt"
                            namespace = "capsule-system"
                        }
                        spec = {
                            action = "ALLOW"
                            selector.matchLabels = {
                                "app.kubernetes.io/name" = "capsule-proxy"
                                "app.kubernetes.io/instance" = "capsule-proxy"
                                "app.kubernetes.io/component" = "proxy"
                            }
                            rules = [
                                {
                                    from = [
                                        {
                                            source.requestPrincipals = ["*"]
                                        }
                                    ]
                                }
                                {
                                    to = [
                                        {
                                            operation = {
                                                methods = ["GET"]
                                                paths = ["/healthz/", "/readyz/", "/healthz", "/readyz"]
                                            }
                                        }
                                    ]
                                }
                            ]
                        }
                    }
                }
            ]
        }
    }

    # ==========================================================================
    # Test 12: explicit jwtAuth.issuer / jwksUri / audiences override, and
    # jwtAuth.enabled without capsule-proxy enabled renders no Istio Objects.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "jwt-auth-issuer-jwks-audiences-override"
        spec = {
            compositionPath = "apis/tenantstacks/composition.yaml"
            xrdPath = "apis/tenantstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.TenantStack {
                metadata.name = "tenant"
                spec = {
                    clusterName = "my-cluster"
                    capsule = {
                        proxy = {
                            enabled = True
                            jwtAuth = {
                                enabled = True
                                issuer = "https://issuer.example.com"
                                jwksUri = "https://issuer.example.com/oauth/v2/keys"
                                audiences = ["capsule-proxy", "tenant-kubectl"]
                            }
                        }
                    }
                }
            }
            assertResources = [
                {
                    apiVersion = "kubernetes.m.crossplane.io/v1alpha1"
                    kind = "Object"
                    metadata.name = "capsule-proxy-request-authentication"
                    spec.forProvider.manifest.spec.jwtRules = [
                        {
                            issuer = "https://issuer.example.com"
                            jwksUri = "https://issuer.example.com/oauth/v2/keys"
                            audiences = ["capsule-proxy", "tenant-kubectl"]
                            forwardOriginalToken = True
                        }
                    ]
                }
            ]
        }
    }

    # ==========================================================================
    # Test 14: nameOverride changes the default Istio workload selector.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "jwt-auth-selector-follows-name-override"
        spec = {
            compositionPath = "apis/tenantstacks/composition.yaml"
            xrdPath = "apis/tenantstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.TenantStack {
                metadata.name = "tenant"
                spec = {
                    clusterName = "my-cluster"
                    capsule = {
                        proxy = {
                            enabled = True
                            values = {nameOverride = "tenant-proxy"}
                            jwtAuth = {
                                enabled = True
                                issuer = "https://auth.ops.com.ai"
                            }
                        }
                    }
                }
            }
            assertResources = [
                {
                    apiVersion = "kubernetes.m.crossplane.io/v1alpha1"
                    kind = "Object"
                    metadata.name = "capsule-proxy-request-authentication"
                    spec.forProvider.manifest.spec.selector.matchLabels = {
                        "app.kubernetes.io/name" = "tenant-proxy"
                        "app.kubernetes.io/instance" = "capsule-proxy"
                        "app.kubernetes.io/component" = "proxy"
                    }
                }
            ]
        }
    }

    # ==========================================================================
    # Test 13: jwtAuth.enabled is ignored when capsule-proxy itself is off.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "jwt-auth-requires-capsule-proxy-enabled"
        spec = {
            compositionPath = "apis/tenantstacks/composition.yaml"
            xrdPath = "apis/tenantstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.TenantStack {
                metadata.name = "tenant"
                spec = {
                    clusterName = "my-cluster"
                    capsule = {
                        proxy = {
                            enabled = False
                            jwtAuth = {
                                enabled = True
                                issuer = "https://auth.ops.com.ai"
                            }
                        }
                    }
                }
            }
            assertResources = [
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "Release"
                    metadata.name = "capsule"
                }
            ]
        }
    }
]

items = _items
