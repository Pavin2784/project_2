pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
        timeout(time: 30, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '15'))
    }

    triggers {
        pollSCM('H/2 * * * *')
    }

    environment {
    DOCKER_CREDS       = credentials('docker')
    DOCKERHUB_USERNAME = 'pavinb'
    IMAGE_REPO         = 'techstore'
    IMAGE_TAG          = "v${BUILD_NUMBER}"

    K8S_DEPLOYMENT     = 'techstore-django'
    K8S_CONTAINER      = 'techstore'
    K8S_INIT_CONTAINER = 'migrate'
    KUBECONFIG         = '/var/lib/jenkins/.kube/config'

    }

    }

    stages {
        stage('Checkout SCM') {
            steps {
                checkout scm
            }
        }

        stage('Build Docker Image') {
            steps {                
                sh '''
                    IMAGE="$DOCKERHUB_username/$IMAGE_REPO:$IMAGE_TAG"
                    echo "Building $IMAGE"
                    docker build -t "$IMAGE" ./app
                '''
            }
        }

        stage('Run Tests') {
            steps {                
                sh '''
                    IMAGE="$DOCKERHUB_username/$IMAGE_REPO:$IMAGE_TAG"
                    docker run --rm "$IMAGE" python manage.py test --noinput -v 2
                '''
            }
        }

        stage('Docker Login') {
            steps {
                sh 'echo "$DOCKER_CREDS_PSW" | docker login -u "pavinb" --password-stdin'
            }
        }

        stage('Push to Docker Hub') {
            steps {
                sh '''
                    IMAGE="$DOCKERHUB_user/$IMAGE_REPO:$IMAGE_TAG"
                    docker push "$IMAGE"
                '''
            }
        }

        stage('Apply Kubernetes') {
            steps {
                script { env.DEPLOY_STARTED = 'true' }
                sh '''
                    IMAGE="$DOCKERHUB_user/$IMAGE_REPO:$IMAGE_TAG"

                    kubectl get secret techstore-secrets >/dev/null 2>&1 || {
                        echo "ERROR: Secret 'techstore-secrets' not found. Run scripts/create-secrets.sh on the server first."
                        exit 1
                    }

                    # Put the real image name into the workspace copy of the manifest (Git is not modified).
                    sed -i "s|DOCKERHUB_USERNAME/techstore:v1|$IMAGE|g" k8s/django-deployment.yaml

                    kubectl apply -f k8s/
                '''
            }
        }

        stage('Update Image') {
            steps {               
                sh '''
                    IMAGE="$DOCKERHUB_user/$IMAGE_REPO:$IMAGE_TAG"
                    kubectl set image deployment/$K8S_DEPLOYMENT \
                        $K8S_CONTAINER="$IMAGE" \
                        $K8S_INIT_CONTAINER="$IMAGE"
                '''
            }
        }

        stage('Rollout Status') {
            steps {
                sh '''
                    kubectl rollout status deployment/$K8S_DEPLOYMENT --timeout=300s
                    kubectl get pods -l app=techstore-django -o wide
                '''
            }
        }
    }

    post {
        success {
            echo "Deployed ${IMAGE_REPO}:${IMAGE_TAG}. Open http://<EC2-public-IP>:30080"
        }
        failure {
            script {               
                if (env.DEPLOY_STARTED == 'true') {
                    sh '''
                        kubectl get pods -o wide || true
                        kubectl describe deployment/$K8S_DEPLOYMENT | tail -n 30 || true
                        kubectl logs deployment/$K8S_DEPLOYMENT --all-containers --tail=50 || true
                        kubectl rollout undo deployment/$K8S_DEPLOYMENT || true
                    '''
                } else {
                    echo 'Pipeline failed before deployment. The running site was not changed.'
                }
            }
        }
        always {
            sh 'docker logout || true'
        }
    }
}
