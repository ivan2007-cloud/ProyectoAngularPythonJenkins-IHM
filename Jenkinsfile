// Función auxiliar creada en este fichero para comprobar si estamos trabajando en la rama principal (main).
// Usa las variables automáticas de Jenkins env.BRANCH_NAME (usada en proyectos Multibranch) o env.GIT_BRANCH
// (usada en proyectos Pipeline normal desde Git) para ver si la rama es 'main' o 'origin/main'.
def esMain() {
    def rama = env.BRANCH_NAME ?: env.GIT_BRANCH ?: ''
    return rama in ['main', 'origin/main']
}

// Bloque principal obligatorio que envuelve y define todo el flujo de trabajo declarativo de Jenkins.
pipeline {
    // Bloque agent: indica dónde se va a ejecutar el pipeline. 'any' significa que Jenkins puede usar
    // cualquier máquina o contenedor disponible (en nuestro caso, el propio contenedor 'jenkins').
    agent any

    // Bloque triggers (Apartado E11): programa a Jenkins para que revise automáticamente cada 2 minutos
    // si hay commits nuevos en nuestro repositorio de GitHub y lance el pipeline solo sin pulsar nada.
    triggers {
        pollSCM('H/2 * * * *')
    }

    // Bloque parameters (Apartado E2): define opciones interactivas que el usuario elige antes de lanzar el build.
    parameters {
        // Parámetro desplegable llamado ENTORNO con dos opciones posibles (por defecto coge la primera: desarrollo).
        choice(name: 'ENTORNO', choices: ['desarrollo', 'producción'], description: 'Elige el entorno de despliegue')
        // Parámetro booleano (casilla de verificación) marcado por defecto (true) para decidir si pasan los tests.
        booleanParam(name: 'EJECUTAR_TEST', defaultValue: true, description: 'Marcar para ejecutar los tests')
    }

    // Bloque environment (Apartado E1): define variables globales reutilizables en cualquier etapa del pipeline.
    environment {
        // Usuario 'deploy' (creado en los Dockerfile de infraestructura) y nombres de los contenedores
        // 'srv-python' y 'srv-angular' (definidos en el archivo docker-compose.yml).
        PY_HOST  = 'deploy@srv-python'
        WEB_HOST = 'deploy@srv-angular'
        // Rutas internas dentro de los servidores destino donde se alojará la aplicación
        // (configuradas previamente en los ficheros miapp.conf de Supervisor y Nginx).
        PY_DIR   = '/opt/miapp-backend'
        WEB_DIR  = '/var/www/miapp'
        // Opción para que SSH acepte automáticamente la huella del servidor remoto sin pedir confirmación manual.
        SSH_OPTS = '-o StrictHostKeyChecking=no'
    }

    // Bloque stages: agrupa de forma ordenada todas las fases por las que pasará nuestro código.
    stages {
        // Etapa 1: descarga el código fuente del proyecto desde el repositorio de GitHub.
        stage('Checkout') {
            // Bloque steps: contiene las instrucciones exactas que se ejecutan en esta etapa.
            // 'checkout scm' descarga el código usando la URL y rama de Git configuradas en este Job de Jenkins.
            steps { checkout scm }
        }

        // Etapa 2: muestra en la consola información básica de la ejecución actual y los parámetros elegidos.
        stage('Info build') {
            // Bloque steps: imprime por pantalla las variables predefinidas de Jenkins (JOB_NAME y BUILD_NUMBER)
            // y los valores elegidos en el bloque parameters (params.ENTORNO y params.EJECUTAR_TEST).
            steps {
                echo "Ejecutando job: ${env.JOB_NAME} | Build número: ${env.BUILD_NUMBER}"
                echo "Entorno seleccionado: ${params.ENTORNO} | Ejecutar tests: ${params.EJECUTAR_TEST}"
            }
        }

        // Etapa 3: prepara el entorno de Python e instala las librerías necesarias para el backend.
        stage('Backend: dependencias') {
            // Bloque steps: entra en la carpeta 'backend' (que viene de nuestro repositorio Git),
            // crea un entorno virtual aislado llamado 'venv', lo activa e instala los paquetes listados
            // en el fichero 'backend/requirements.txt' más las herramientas 'pytest' y 'flake8'.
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

        // Etapa 4: revisa que el código Python esté bien escrito y cumpla las reglas de estilo.
        stage('Backend: lint') {
            // Bloque steps: entra en la carpeta 'backend' del repositorio, activa el entorno virtual 'venv'
            // creado en la etapa anterior y analiza el archivo 'app.py' y la carpeta 'tests' con flake8.
            steps {
                dir('backend') {
                    sh '. venv/bin/activate && flake8 app.py tests --max-line-length=120'
                }
            }
        }

        // Etapa 5: descarga e instala los paquetes de Node.js necesarios para el frontend antes de lanzar los tests.
        stage('Frontend: dependencias') {
            // Bloque steps: entra en la carpeta 'frontend' (del repositorio Git) e instala las dependencias
            // definidas en el archivo 'frontend/package.json'.
            steps {
                dir('frontend') { sh 'npm install --no-audit --no-fund' }
            }
        }

        // Etapa 6 (Apartado E4): etapa padre que ejecuta a la vez los tests del backend y del frontend para ahorrar tiempo.
        stage('Tests en Paralelo') {
            // Condición when (Apartado E2): solo ejecuta este bloque paralelo si EJECUTAR_TEST está marcado.
            when {
                expression { return params.EJECUTAR_TEST == true }
            }
            // Bloque parallel: lanza simultáneamente las dos sub-etapas internas en lugar de esperar una a la otra.
            parallel {
                // Rama paralela 1 (Apartado E6): ejecuta las pruebas automáticas del backend en Python
                // y genera el informe XML 'resultados.xml' para que Jenkins lo muestre gráficamente.
                stage('Test Backend') {
                    // Bloque steps: dentro de 'backend', activa 'venv' y lanza pytest guardando el informe en 'resultados.xml'.
                    steps {
                        dir('backend') {
                            sh '. venv/bin/activate && pytest --junitxml=resultados.xml'
                        }
                    }
                    // Bloque post de etapa (Apartado E6): publica siempre el resultado de 'backend/resultados.xml' en Jenkins.
                    post {
                        always {
                            junit 'backend/resultados.xml'
                        }
                    }
                }

                // Rama paralela 2: ejecuta las pruebas unitarias de la interfaz web en Angular.
                stage('Test Frontend') {
                    // Bloque steps: dentro de 'frontend', lanza los tests usando el navegador oculto 'ChromeHeadlessCI'.
                    steps {
                        dir('frontend') {
                            sh 'npx ng test --watch=false --browsers=ChromeHeadlessCI'
                        }
                    }
                }
            }
        }

        // Etapa 7 (Apartado E7): compila el proyecto Angular y archiva el resultado en Jenkins.
        stage('Frontend: build') {
            // Bloque steps: primero compila Angular generando 'frontend/dist/tareas/browser/' (definido en angular.json)
            // y después usa 'archiveArtifacts' para guardar todos los ficheros de 'frontend/dist/**' en Jenkins.
            steps {
                dir('frontend') { sh 'npx ng build --configuration production' }
                archiveArtifacts artifacts: 'frontend/dist/**', fingerprint: true
            }
        }

        // Etapa 8 (Apartado E10): pausa el pipeline antes de desplegar para pedir autorización manual.
        stage('Aprobación Despliegue') {
            // Bloque steps: envuelve el comando 'input' en un 'timeout' de 2 minutos para que, si nadie
            // pulsa aceptar o rechazar en ese tiempo, el build se aborte solo y no quede colgado.
            steps {
                timeout(time: 2, unit: 'MINUTES') {
                    input message: '¿Autorizas el despliegue de la aplicación?', ok: 'Sí, desplegar'
                }
            }
        }

        // Etapa 9: envía el código del backend al servidor Python y reinicia el servicio.
        stage('Deploy backend') {
            // Condición when: esta etapa solo se ejecuta si la función esMain() devuelve verdadero (rama main).
            when { expression { esMain() } }
            // Bloque steps: carga la credencial SSH 'ssh-deploy' (guardada manualmente en Jenkins con la clave
            // privada generada por scripts/gen-keys.sh) para poder conectarse sin contraseña al servidor.
            steps {
                sshagent(['ssh-deploy']) {
                    sh '''
                      set -eu

                      echo "[Deploy backend] Sincronizando archivos..."
                      # Copia los archivos de la carpeta local 'backend/' hacia la ruta indicada por las variables
                      # $PY_HOST (deploy@srv-python) y $PY_DIR (/opt/miapp-backend) definidas en 'environment',
                      # usando las opciones de $SSH_OPTS y excluyendo archivos temporales, de tests y los informes XML.
                      rsync -az --delete \
                        --itemize-changes \
                        --exclude venv --exclude tests --exclude __pycache__ --exclude pytest.ini --exclude report.xml --exclude resultados.xml \
                        -e "ssh $SSH_OPTS" backend/ $PY_HOST:$PY_DIR/

                      echo "[Deploy backend] Instalando dependencias y reiniciando el servicio..."
                      # Se conecta por SSH a $PY_HOST (deploy@srv-python), entra en la ruta '/opt/miapp-backend'
                      # del contenedor, crea/activa su entorno virtual 'venv', instala 'requirements.txt'
                      # y reinicia el servicio 'miapp-backend' gestionado por Supervisor (infra/srv-python/miapp.conf).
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

        // Etapa 10: sube la web compilada de Angular al servidor Nginx.
        stage('Deploy frontend') {
            // Condición when: solo despliega si estamos en la rama principal (main).
            when { expression { esMain() } }
            // Bloque steps: usa la credencial 'ssh-deploy' de Jenkins para copiar mediante rsync los archivos
            // compilados desde 'frontend/dist/tareas/browser/' hacia el servidor y carpeta definidos en
            // las variables $WEB_HOST (deploy@srv-angular) y $WEB_DIR (/var/www/miapp) de 'environment'.
            steps {
                sshagent(['ssh-deploy']) {
                    sh '''
                      rsync -az --delete -e "ssh $SSH_OPTS" \
                        frontend/dist/tareas/browser/ $WEB_HOST:$WEB_DIR/
                    '''
                }
            }
        }

        // Etapa 11: hace una comprobación rápida (smoke test) para ver si las URLs responden.
        stage('Smoke test') {
            // Condición when: solo se ejecuta si se ha desplegado desde la rama main.
            when { expression { esMain() } }
            // Bloque steps: lanza peticiones HTTP con curl contra los contenedores 'srv-python' y 'srv-angular'
            // (nombres de red definidos en docker-compose.yml) comprobando las rutas '/api/health', '/' y '/api/tareas'.
            steps {
                sh '''
                  curl -f --retry 10 --retry-delay 2 --retry-connrefused http://srv-python:8000/api/health
                  curl -f --retry 5  --retry-delay 2 http://srv-angular/
                  curl -f --retry 5  --retry-delay 2 http://srv-angular/api/tareas
                '''
            }
        }

        // Etapa 12: verificación final del despliegue añadida en el apartado C.2.
        stage('Verificar despliegue') {
            // Bloque steps: reintenta hasta 5 veces (esperando 3 segundos entre intentos) conectar con curl
            // al backend ('http://srv-python:8000/api/health') y al proxy del frontend ('http://srv-angular/api/tareas').
            // Si alguno no responde, marca el build como fallido.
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

    // Bloque post global (Apartado E9): acciones finales que Jenkins ejecuta al terminar el pipeline
    // mostrando mensajes distintos con las variables automáticas JOB_NAME, BUILD_NUMBER y BUILD_URL.
    post {
        // Se ejecuta siempre al final, haya ido bien o haya fallado alguna etapa.
        always {
            echo "Pipeline finalizado: ${env.JOB_NAME} #${env.BUILD_NUMBER} - Ver en: ${env.BUILD_URL}"
        }
        // Se ejecuta únicamente si todas las etapas anteriores han terminado bien (en verde).
        success {
            echo "ÉXITO: El despliegue de ${env.JOB_NAME} (#${env.BUILD_NUMBER}) ha terminado correctamente."
        }
        // Se ejecuta únicamente si alguna etapa del pipeline ha fallado (en rojo).
        failure {
            echo "FALLO: Algo ha salido mal en ${env.JOB_NAME} (#${env.BUILD_NUMBER}). Revisa ${env.BUILD_URL}"
        }
    }
}