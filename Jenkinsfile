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
        DOCKERHUB_USERNAME = 'pavinb'
        IMAGE_REPO         = 'techstore'
        IMAGE_TAG          = "v${BUILD_NUMBER}"

        K8S_DEPLOYMENT     = 'techstore-django'
        K8S_CONTAINER      = 'techstore'
        K8S_INIT_CONTAINER = 'migrate'
        K8S_NAMESPACE      = 'techstore'
        KUBECONFIG         = '/var/lib/jenkins/.kube/config'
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
                    IMAGE="$DOCKERHUB_USERNAME/$IMAGE_REPO:$IMAGE_TAG"

                    echo "Building $IMAGE"

                    docker build -t "$IMAGE" ./app
                '''
            }
        }

        stage('Run Tests') {
            steps {
                sh '''
                    IMAGE="$DOCKERHUB_USERNAME/$IMAGE_REPO:$IMAGE_TAG"

                    docker run --rm "$IMAGE" \
                        python manage.py test --noinput -v 2
                '''
            }
        }

        stage('Docker Login') {
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'docker',
                        usernameVariable: 'DOCKER_USER',
                        passwordVariable: 'DOCKER_PASS'
                    )
                ]) {
                    sh '''
                        echo "$DOCKER_PASS" | docker login \
                            -u "$DOCKER_USER" --password-stdin
                    '''
                }
            }
        }

        stage('Push to Docker Hub') {
            steps {
                sh '''
                    IMAGE="$DOCKERHUB_USERNAME/$IMAGE_REPO:$IMAGE_TAG"

                    docker push "$IMAGE"
                '''
            }
        }

        stage('Apply Kubernetes') {
            steps {
                script {
                    env.DEPLOY_STARTED = 'true'
                }

                sh '''
                    kubectl get secret techstore-secrets \
                        -n "$K8S_NAMESPACE" >/dev/null 2>&1 || {
                        echo "ERROR: Secret techstore-secrets not found."
                        exit 1
                    }

                    kubectl apply -f k8s/ -n "$K8S_NAMESPACE"
                '''
            }
        }

        stage('Update Image') {
            steps {
                sh '''
                    IMAGE="$DOCKERHUB_USERNAME/$IMAGE_REPO:$IMAGE_TAG"

                    kubectl set image deployment/$K8S_DEPLOYMENT \
                        $K8S_CONTAINER="$IMAGE" \
                        $K8S_INIT_CONTAINER="$IMAGE" \
                        -n "$K8S_NAMESPACE"
                '''
            }
        }

        stage('Rollout Status') {
            steps {
                sh '''
                    kubectl rollout status deployment/$K8S_DEPLOYMENT \
                        -n "$K8S_NAMESPACE" \
                        --timeout=300s

                    kubectl get pods -n "$K8S_NAMESPACE" -o wide
                '''
            }
        }
    }

    post {

        success {
            echo "Deployment successful!"
            echo "Image: ${DOCKERHUB_USERNAME}/${IMAGE_REPO}:${IMAGE_TAG}"
            echo "Open http://<EC2-public-IP>:30080"
        }

        failure {
            script {
                if (env.DEPLOY_STARTED == 'true') {
                    echo "Deployment failed. Checking Kubernetes resources."

                    sh '''
                        kubectl get pods -n "$K8S_NAMESPACE" -o wide || true

                        kubectl describe deployment/$K8S_DEPLOYMENT \
                            -n "$K8S_NAMESPACE" | tail -n 30 || true

                        kubectl logs deployment/$K8S_DEPLOYMENT \
                            -n "$K8S_NAMESPACE" \
                            --all-containers=true \
                            --tail=50 || true
                    '''
                } else {
                    echo 'Pipeline failed before deployment. The running site was not changed.'
                }
            }
        }

        cleanup {
            echo 'Pipeline execution completed.'
        }
    }
}
