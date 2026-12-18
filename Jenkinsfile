pipeline {
    agent any

    tools {
        nodejs 'node-lts'
    }

    stages {
        stage('Instalar dependencias') {
            steps {
                sh 'npm ci'
            }
        }
        stage('Correr tests') {
            steps {
                sh 'rm -rf reports'
                sh 'npm run test:report'
            }
        }
    }

    post {
        always {
            archiveArtifacts artifacts: 'reports/**', allowEmptyArchive: true
        }
    }
}
