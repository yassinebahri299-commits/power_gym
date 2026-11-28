// =====================================================================
// Pipeline 3 - Versioned build on tag vX.Y.Z (with artifact archiving)
// Agent: Windows (bat). Needs: Git, Docker Desktop, PowerShell.
// =====================================================================
def IMAGE         = 'power_gym'
def PREFIX        = 'tag'
def PORT_BASE     = 3300
def NODE_VERSIONS = ['20', '22']

def writeReport(String status, List versions) {
    def ref = env.TAG_NAME ?: env.BRANCH_NAME
    if (env.CHANGE_ID) { ref = "PR-${env.CHANGE_ID} (${env.CHANGE_BRANCH} -> ${env.CHANGE_TARGET})" }
    def lines = []
    lines << 'PIPELINE REPORT - Versioned build (tag)'
    lines << "Job     : ${env.JOB_NAME}"
    lines << "Build   : #${env.BUILD_NUMBER}"
    lines << "Ref     : ${ref}"
    lines << "Commit  : ${env.SHORT_SHA}"
    lines << "Status  : ${status}"
    lines << "URL     : ${env.BUILD_URL}"
    lines << ''
    lines << 'Smoke results:'
    for (v in versions) {
        def f = "reports/smoke-node${v}.txt"
        lines << (fileExists(f) ? readFile(f).trim() : "node${v}: no smoke result (stage not reached)")
    }
    writeFile file: 'reports/pipeline-report.txt', text: lines.join('\n') + '\n'
}

def cleanup(String prefix, List versions) {
    for (v in versions) {
        bat "docker rm -f power_gym-${prefix}-node${v} >nul 2>&1 & exit /b 0"
    }
}

pipeline {
    agent any

    options {
        skipDefaultCheckout()
        timestamps()
        timeout(time: 20, unit: 'MINUTES')
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '15'))
    }

    stages {

        stage('Checkout') {
            steps {
                checkout scm
                script {
                    env.SHORT_SHA = bat(returnStdout: true, script: '@git rev-parse --short HEAD').trim()
                }
                echo "Checked out commit ${env.SHORT_SHA}"
            }
        }

        stage('Setup') {
            steps {
                script {
                    def tag = env.TAG_NAME ?: ''
                    if (!(tag ==~ /^v\d+\.\d+\.\d+$/)) {
                        error("This pipeline only runs on tags like vX.Y.Z (got '${tag}')")
                    }
                    echo "Building release ${tag}"
                }
                bat '''
                    @echo off
                    docker --version
                    git --version
                    if exist reports rmdir /s /q reports
                    mkdir reports
                    mkdir artifacts
                '''
            }
        }

        stage('Lint') {
            steps {
                bat '''
                    docker build --progress=plain --target lint -t power_gym:lint . > reports\\lint.log 2>&1
                    set RC=%ERRORLEVEL%
                    type reports\\lint.log
                    exit /b %RC%
                '''
            }
        }

        stage('Build') {
            steps {
                script {
                    def branches = [:]
                    for (int i = 0; i < NODE_VERSIONS.size(); i++) {
                        def v = NODE_VERSIONS[i]
                        branches["Node ${v}"] = {
                            bat """
                                docker build --progress=plain --build-arg NODE_VERSION=${v} -t ${IMAGE}:${env.TAG_NAME}-node${v} . > reports\\build-node${v}.log 2>&1
                                set RC=%ERRORLEVEL%
                                type reports\\build-node${v}.log
                                exit /b %RC%
                            """
                        }
                    }
                    parallel branches
                }
            }
        }

        stage('Run (Docker)') {
            steps {
                script {
                    for (int i = 0; i < NODE_VERSIONS.size(); i++) {
                        def v    = NODE_VERSIONS[i]
                        def port = PORT_BASE + i + 1
                        bat """
                            docker rm -f ${IMAGE}-${PREFIX}-node${v} >nul 2>&1
                            docker run -d --name ${IMAGE}-${PREFIX}-node${v} -p ${port}:80 ${IMAGE}:${env.TAG_NAME}-node${v}
                        """
                    }
                }
            }
        }

        stage('Smoke Test') {
            steps {
                script {
                    def branches = [:]
                    for (int i = 0; i < NODE_VERSIONS.size(); i++) {
                        def v    = NODE_VERSIONS[i]
                        def port = PORT_BASE + i + 1
                        branches["Smoke Node ${v}"] = {
                            bat "powershell -NoProfile -ExecutionPolicy Bypass -File scripts\\smoke.ps1 -Url http://localhost:${port} -Label node${v} -Out reports\\smoke-node${v}.txt"
                        }
                    }
                    parallel branches
                }
            }
        }

        stage('Archive Artifacts') {
            steps {
                script {
                    writeReport(currentBuild.currentResult, NODE_VERSIONS)
                    // primary runtime = first version in the list
                    bat "docker tag ${IMAGE}:${env.TAG_NAME}-node${NODE_VERSIONS[0]} ${IMAGE}:${env.TAG_NAME}"
                    bat "docker save ${IMAGE}:${env.TAG_NAME} -o artifacts\\power_gym-${env.TAG_NAME}.tar"
                }
                archiveArtifacts artifacts: 'reports/**,artifacts/*.tar', fingerprint: true
            }
        }

        stage('Cleanup') {
            steps {
                script { cleanup(PREFIX, NODE_VERSIONS) }
            }
        }
    }

    post {
        always {
            script {
                writeReport(currentBuild.currentResult, NODE_VERSIONS)
                cleanup(PREFIX, NODE_VERSIONS)
            }
            archiveArtifacts artifacts: 'reports/**', allowEmptyArchive: true, fingerprint: true
        }
        success { echo "RELEASE ${env.TAG_NAME} PASSED" }
        failure { echo "RELEASE ${env.TAG_NAME} FAILED - see reports/ for logs" }
    }
}
