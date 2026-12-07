// Funciona tanto en Multibranch (BRANCH_NAME) como en Pipeline desde SCM (GIT_BRANCH)
def esMain() {
    def rama = env.BRANCH_NAME ?: env.GIT_BRANCH ?: ''
    return rama in ['main', 'origin/main']
}

pipeline {
    agent any

    environment {
        PY_HOST  = 'deploy@srv-python'
        WEB_HOST = 'deploy@srv-angular'
        PY_DIR   = '/opt/miapp-backend'
        WEB_DIR  = '/var/www/miapp'
        SSH_OPTS = '-o StrictHostKeyChecking=no'
    }

    stages {
        stage('Checkout') {
            steps { checkout scm }
        }

        stage('Info build') {
            steps {
                echo "Ejecutando job: ${env.JOB_NAME} | Build número: ${env.BUILD_NUMBER}"
            }
        }

        stage('Backend: dependencias') {
            steps {
                dir('backend') {
                    sh '''
                      python3 -m venv venv
                      . venv/bin/activate
                      pip install -q -r requirements.txt pytest flake8
                    '''
                }
            }
        }

        stage('Backend: lint') {
            steps {
                dir('backend') {
                    sh '. venv/bin/activate && flake8 app.py tests --max-line-length=120'
                }
            }
        }

        stage('Backend: tests') {
            steps {
                dir('backend') {
                    sh '. venv/bin/activate && pytest --junitxml=report.xml'
                }
            }
            post { always { junit 'backend/report.xml' } }
        }

        stage('Frontend: dependencias') {
            steps {
                // Con package-lock.json commiteado, cambiar por: npm ci
                dir('frontend') { sh 'npm install --no-audit --no-fund' }
            }
        }

        stage('Frontend: tests') {
            steps {
                dir('frontend') {
                    sh 'npx ng test --watch=false --browsers=ChromeHeadlessCI'
                }
            }
        }

        stage('Frontend: build') {
            steps {
                dir('frontend') { sh 'npx ng build --configuration production' }
            }
        }

        stage('Deploy backend') {
            when { expression { esMain() } }
            steps {
                sshagent(['ssh-deploy']) {
                    sh '''
                      set -eu

                      echo "[Deploy backend] Sincronizando archivos..."
                      rsync -az --delete \
                        --itemize-changes \
                        --exclude venv --exclude tests --exclude __pycache__ --exclude pytest.ini --exclude report.xml \
                        -e "ssh $SSH_OPTS" backend/ $PY_HOST:$PY_DIR/

                      echo "[Deploy backend] Instalando dependencias y reiniciando el servicio..."
                      ssh $SSH_OPTS $PY_HOST '
                        set -eu
                        cd /opt/miapp-backend &&
                        python3 -m venv venv &&
                        . venv/bin/activate &&
                        pip install -r requirements.txt &&
                        (sudo supervisorctl restart miapp-backend || sudo supervisorctl start miapp-backend)
                      '

                      echo "[Deploy backend] Despliegue terminado."
                    '''
                }
            }
        }

        stage('Deploy frontend') {
            when { expression { esMain() } }
            steps {
                sshagent(['ssh-deploy']) {
                    sh '''
                      rsync -az --delete -e "ssh $SSH_OPTS" \
                        frontend/dist/tareas/browser/ $WEB_HOST:$WEB_DIR/
                    '''
                }
            }
        }

        stage('Smoke test') {
            when { expression { esMain() } }
            steps {
                sh '''
                  curl -f --retry 10 --retry-delay 2 --retry-connrefused http://srv-python:8000/api/health
                  curl -f --retry 5  --retry-delay 2 http://srv-angular/
                  curl -f --retry 5  --retry-delay 2 http://srv-angular/api/tareas
                '''
            }
        }

    stage('Verificar despliegue') {
    steps {
        // Reintenta hasta 5 veces esperando 3 segundos por si el servicio tarda en arrancar
        retry(5) {
            sh 'sleep 3 && curl -fsS http://srv-python:8000/api/health'
        }
        retry(5) {
            sh 'sleep 3 && curl -fsS http://srv-angular/api/tareas'
        }
    }
}

    }

    post {
        success { echo 'Despliegue correcto' }
        failure { echo 'El pipeline ha fallado' }
        // Ampliación para los alumnos: enviar aquí una notificación (mail, Slack, Discord...)
    }
}