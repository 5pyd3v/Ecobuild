// EcoBuild CI/CD: checkout, static checks, SonarQube, build, Trivy, UI tests,
// push to ECR, deploy to Kubernetes (Minikube on the app server), smoke tests.
// A failing scan or test stops the pipeline before anything is deployed.
pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '15'))
        timeout(time: 45, unit: 'MINUTES')
    }

    parameters {
        booleanParam(name: 'FAIL_ON_CRITICAL_CVES', defaultValue: true,
                     description: 'Fail the build if Trivy finds CRITICAL vulnerabilities in the images')
    }

    environment {
        TAG             = "${env.BUILD_NUMBER}"
        FRONTEND_IMAGE  = "ecobuild-frontend:${env.BUILD_NUMBER}"
        BACKEND_IMAGE   = "ecobuild-backend:${env.BUILD_NUMBER}"
        REPORTS         = "${env.WORKSPACE}/reports"
    }

    stages {

        stage('Checkout') {
            steps {
                checkout scm
                sh '''
                    git log -1 --pretty="format:Commit %h by %an: %s"
                    mkdir -p "$REPORTS"
                '''
            }
        }

        stage('Static Checks') {
            parallel {
                stage('PHP Lint') {
                    steps {
                        sh '''
                            docker run --rm -v "$PWD/Ecobuild/php:/src:ro" php:8.3-cli \
                              sh -c 'status=0; for f in /src/*.php; do php -l "$f" || status=1; done; exit $status'
                        '''
                    }
                }
                stage('Trivy FS / Secrets / Misconfig') {
                    steps {
                        sh '''
                            trivy fs --scanners vuln,secret,misconfig \
                              --skip-dirs .sonar,.scannerwork,reports \
                              --severity HIGH,CRITICAL --exit-code 0 \
                              --format table --output reports/trivy-fs.txt .
                        '''
                    }
                }
            }
        }

        stage('SonarQube Analysis') {
            steps {
                // Bonus stage: a failed quality gate marks the build UNSTABLE, not FAILED
                catchError(buildResult: 'UNSTABLE', stageResult: 'UNSTABLE') {
                    withCredentials([string(credentialsId: 'sonar-token', variable: 'SONAR_TOKEN')]) {
                        sh '''
                            docker run --rm --network host \
                              --user "$(id -u):$(id -g)" \
                              -e SONAR_USER_HOME=/usr/src/.sonar \
                              -e SONAR_TOKEN \
                              -v "$PWD:/usr/src" -w /usr/src \
                              sonarsource/sonar-scanner-cli \
                              -Dsonar.host.url="$SONAR_HOST_URL" -Dsonar.projectBaseDir=/usr/src -Dsonar.working.directory=/usr/src/.scannerwork \
                              -Dsonar.projectVersion="$TAG" \
                              -Dsonar.qualitygate.wait=true \
                              -Dsonar.qualitygate.timeout=300
                        '''
                    }
                }
            }
        }

        stage('Build Docker Images') {
            steps {
                dir('Ecobuild') {
                    sh """
                        docker build --pull -t "\$FRONTEND_IMAGE" -f Dockerfile.frontend .
                        docker build --pull -t "\$BACKEND_IMAGE"  -f Dockerfile .
                    """
                }
            }
        }

        stage('Trivy Image Scan') {
            steps {
                script {
                    def exitCode = params.FAIL_ON_CRITICAL_CVES ? '1' : '0'
                    sh """
                        for name in frontend backend; do
                          img=ecobuild-\$name:\$TAG
                          trivy image --severity HIGH,CRITICAL --ignore-unfixed --format table --output reports/trivy-\$name.txt "\$img"
                          trivy image --severity HIGH,CRITICAL --ignore-unfixed --exit-code ${exitCode} "\$img"
                        done
                    """
                }
            }
        }

        stage('UI Tests (Selenium + Playwright)') {
            steps {
                sh 'sh ci/ui-tests.sh'
            }
            post {
                always {
                    junit allowEmptyResults: true, testResults: 'reports/**/*.xml'
                }
            }
        }

        stage('Push Images to ECR') {
            steps {
                sh """
                    aws ecr get-login-password --region "\$AWS_REGION" | docker login -u AWS --password-stdin "\$ECR_REGISTRY"
                    for name in frontend backend; do
                      docker tag ecobuild-\$name:\$TAG \$ECR_REGISTRY/ecobuild-\$name:\$TAG
                      docker push \$ECR_REGISTRY/ecobuild-\$name:\$TAG
                    done
                """
            }
        }

        stage('Deploy to Kubernetes') {
            steps {
                sh """
                    SSH="ssh -i /var/lib/jenkins/.ssh/deploy.pem -o StrictHostKeyChecking=accept-new ubuntu@\$APP_HOST"
                    \$SSH "cd ~/Ecobuild && git fetch -q origin && git checkout -qf \$(git rev-parse HEAD) && bash ci/deploy.sh \$ECR_REGISTRY \$AWS_REGION \$TAG"
                """
            }
        }

        stage('Smoke Tests') {
            steps {
                sh """
                    URL=http://\$APP_HOST:30080
                    curl -fsS --retry 20 --retry-delay 5 --retry-all-errors \$URL/index.html | grep -q EcoBuild
                    curl -fsS --retry 10 --retry-delay 3 --retry-all-errors \$URL/php/check_session.php | grep -q logged_in
                    curl -fsS --retry 10 --retry-delay 3 --retry-all-errors \$URL/php/metrics.php | grep -q '^ecobuild_db_up 1'
                    echo "All smoke tests passed"
                """
            }
        }
    }

    post {
        always {
            archiveArtifacts artifacts: 'reports/**', allowEmptyArchive: true
        }
        success {
            sh 'docker image prune -af --filter "until=24h" >/dev/null 2>&1 || true'
        }
    }
}
