#!/bin/sh
# Creates or updates the online checker. Everything it makes is named trinetra-look.
# Needs the AWS CLI signed in (profile "trinetra") and pip. Writes cloud/online.json for the phone; never commit it.
set -eu
cd "$(dirname "$0")"
export AWS_PROFILE="${AWS_PROFILE:-trinetra}" AWS_DEFAULT_REGION=us-east-1 AWS_PAGER=
NAME=trinetra-look
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
ROLE=arn:aws:iam::$ACCOUNT:role/$NAME

rm -rf build && mkdir build
pip3 install -q --disable-pip-version-check --platform manylinux2014_aarch64 --python-version 3.13 --implementation cp --only-binary=:all: --target build anthropic
cp look.py build/ && (cd build && zip -qr ../build.zip . -x '*/__pycache__/*')

if ! aws iam get-role --role-name $NAME >/dev/null 2>&1; then
  aws iam create-role --role-name $NAME --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"lambda.amazonaws.com"},"Action":"sts:AssumeRole"}]}' >/dev/null
  aws iam attach-role-policy --role-name $NAME --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
  sleep 10
fi
aws iam put-role-policy --role-name $NAME --policy-name claude --policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["bedrock:InvokeModel","bedrock:InvokeModelWithResponseStream","bedrock-mantle:CreateInference"],"Resource":"*"}]}'

[ -f online.json ] && KEY=$(python3 -c 'import json;print(json.load(open("online.json"))["key"])') || KEY=$(openssl rand -hex 24)
if aws lambda get-function --function-name $NAME >/dev/null 2>&1; then
  aws lambda update-function-code --function-name $NAME --zip-file fileb://build.zip >/dev/null
else
  aws lambda create-function --function-name $NAME --runtime python3.13 --architectures arm64 --handler look.handler --role "$ROLE" \
    --timeout 15 --memory-size 1024 --environment "Variables={TRINETRA_KEY=$KEY}" --zip-file fileb://build.zip >/dev/null
  aws lambda create-function-url-config --function-name $NAME --auth-type NONE >/dev/null
  aws lambda add-permission --function-name $NAME --statement-id url --action lambda:InvokeFunctionUrl --principal '*' --function-url-auth-type NONE >/dev/null
  aws lambda add-permission --function-name $NAME --statement-id invoke --action lambda:InvokeFunction --principal '*' --invoked-via-function-url >/dev/null
fi
aws lambda wait function-active-v2 --function-name $NAME; aws lambda wait function-updated-v2 --function-name $NAME
aws logs create-log-group --log-group-name /aws/lambda/$NAME 2>/dev/null || true
aws logs put-retention-policy --log-group-name /aws/lambda/$NAME --retention-in-days 7
URL=$(aws lambda get-function-url-config --function-name $NAME --query FunctionUrl --output text)
(umask 077; printf '{"url": "%s", "key": "%s"}\n' "$URL" "$KEY" > online.json)
rm -rf build build.zip
echo "Ready: $URL"
