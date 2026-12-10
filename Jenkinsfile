pipeline {
    agent {
        kubernetes {
            podRetention never()
            yaml '''
apiVersion: v1
kind: Pod
spec:
  automountServiceAccountToken: false
  activeDeadlineSeconds: 1800
  containers:
    - name: tools
      image: alpine/k8s:1.27.4
      command: ['cat']
      tty: true
      resources:
        requests: {cpu: 75m, memory: 96Mi}
        limits: {memory: 256Mi}
    - name: mysql
      image: mysql:8.0.44
      args: ['mysqld', '--skip-networking', '--innodb-buffer-pool-size=64M', '--performance-schema=OFF']
      env:
        - {name: MYSQL_ALLOW_EMPTY_PASSWORD, value: 'yes'}
        - {name: MYSQL_DATABASE, value: coin_ci}
        - {name: MYSQL_INITDB_SKIP_TZINFO, value: '1'}
      resources:
        requests: {cpu: 100m, memory: 192Mi}
        limits: {memory: 512Mi}
      volumeMounts:
        - {name: mysql-data, mountPath: /var/lib/mysql}
    - name: app-builder
      image: ghcr.io/osscontainertools/kaniko:v1.28.0-debug@sha256:eaa584c90089955adc0c48773c4e4670b55383eb13372bbf56a9cf7238bde69f
      command: ['/busybox/cat']
      tty: true
      resources:
        requests: {cpu: 100m, memory: 128Mi}
        limits: {memory: 768Mi}
    - name: db-builder
      image: ghcr.io/osscontainertools/kaniko:v1.28.0-debug@sha256:eaa584c90089955adc0c48773c4e4670b55383eb13372bbf56a9cf7238bde69f
      command: ['/busybox/cat']
      tty: true
      resources:
        requests: {cpu: 50m, memory: 64Mi}
        limits: {memory: 384Mi}
  volumes:
    - {name: mysql-data, emptyDir: {}}
'''
        }
    }

    options {
        skipDefaultCheckout()
        disableConcurrentBuilds()
        timeout(time: 25, unit: 'MINUTES')
    }

    stages {
        stage('Checkout GitHub') {
            steps {
                script {
                    env.COIN_COMMIT = checkout(scm).GIT_COMMIT
                }
                sh '''
                    set -eu
                    test "$(git rev-parse HEAD)" = "$COIN_COMMIT"
                    printf 'GitHub revision: %s\\n' "$COIN_COMMIT"
                    test -s db/dump.sql
                    sha256sum db/dump.sql
                '''
            }
        }
        stage('Check Kubernetes and live DB connectivity') {
            steps {
                container('tools') {
                    withCredentials([file(credentialsId: 'kubeconfig-secret-id', variable: 'KUBECONFIG')]) {
                        sh '''
                            set -eu
                            kubectl --request-timeout=10s get nodes
                            for name in master worker1 worker2; do
                                ready=$(kubectl --request-timeout=10s get node "$name" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
                                test "$ready" = True
                            done
                        '''
                    }
                    sh 'nc -z -w 5 mysql-proxysql.default.svc.cluster.local 3306'
                }
            }
        }
        stage('Restore and validate GitHub dump') {
            steps {
                container('mysql') {
                    sh 'sh ci/check-dump.sh'
                }
            }
        }
        stage('Build application image') {
            steps {
                container(name: 'app-builder', shell: '/busybox/sh') {
                    sh '''#!/busybox/sh
                        set -eu
                        /kaniko/executor --context "dir://$WORKSPACE" --dockerfile "$WORKSPACE/Dockerfile" \\
                          --no-push --no-push-cache --digest-file "$WORKSPACE/coin-app.digest"
                        printf 'Built Coin app image: '; cat "$WORKSPACE/coin-app.digest"
                    '''
                }
            }
        }
        stage('Build database image') {
            steps {
                container(name: 'db-builder', shell: '/busybox/sh') {
                    sh '''#!/busybox/sh
                        set -eu
                        /kaniko/executor --context "dir://$WORKSPACE" --dockerfile "$WORKSPACE/db/Dockerfile" \\
                          --no-push --no-push-cache --digest-file "$WORKSPACE/coin-db.digest"
                        printf 'Built Coin database image: '; cat "$WORKSPACE/coin-db.digest"
                    '''
                }
            }
        }
        stage('Check live application and frontend') {
            steps {
                container('tools') {
                    sh '''
                        set -eu
                        backend=http://coin-demo-backend.default.svc.cluster.local:3000
                        frontend=http://coin-demo-frontend.default.svc.cluster.local
                        for url in "$backend/health/ready" "$frontend/health" "$frontend/" "$frontend/api/assets"; do
                            curl -fsS --max-time 15 -o /dev/null -w "%{http_code} $url\\n" "$url"
                        done
                    '''
                }
            }
        }
    }
}
